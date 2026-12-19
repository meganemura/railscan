# frozen_string_literal: true

require_relative "job_inventory"
require_relative "job_outcomes" if ENV["JOB_OUTCOMES"]
require_relative "job_keywords" if ENV["KEYWORD_FLOW"]
require "tmpdir"
require "fileutils"

# Isolated shop replay. Build every overlay against the immutable baseline.
# An input inferred at a previous round must justify itself again.
app,report,out,overlay = ARGV
Dir.mkdir(out)
seed = JSON.parse(File.read(report))
raise unless seed.fetch("failed").empty? && seed.fetch("missing").empty?
base = "#{app}/sig/sigfactory"
prepared, = Sigfactory::CLI.new(root:app).send(:prepare,frozen:true)
raise unless prepared.class.name == seed["checker"]
libs = Sigfactory::Facts.load("#{app}/.sigfactory/facts.json").libraries.loaded
models = JSON.parse(File.read("#{app}/.sigfactory/facts.json"))["models"].map { "::#{_1['name']}" }
defs = Inventory.measure(app,base).select { _1[:key].last == :perform }
targets = seed["rows"].select { _1["override"] }.map do |row|
  matches = defs.select { _1[:path] == row["path"] && _1[:node].name_loc.start_offset == row["def_byte"] }
  raise unless matches.one? && matches.first[:sha] == row["sha"] && matches.first[:types] == row["before"]
  [row["owner"],matches.first]
end.to_h
raise unless targets.size == seed["parent_holds"]
baseline = targets.transform_values { _1[:types] }
baseline_calls = nil
snapshots = []
cache = {}
previous = baseline
scenarios = %w[normal unknown restored]
scenarios.insert(1,"unknown-label","unknown-switch") if ENV["PARTIAL_FLOW"]
scenarios.each do |mode|
  seen = {}
  loop do
    raise "cycle" if seen[previous] || seen.size > 20
    seen[previous] = true
    path = "#{out}/round-#{snapshots.length}"
    Dir.mkdir(path)
    sig = "#{path}/sig"
    FileUtils.cp_r(overlay || base,sig)
    edits = Hash.new { |h,k| h[k] = [] }
    targets.each do |owner,r|
      f = r[:member].overloads.first.method_type.type
      keywords = f.required_keywords.merge(f.optional_keywords)
      types = r[:node].parameters&.compact_child_nodes.to_a.map.with_index do |parameter,i|
        if Prism::RequiredParameterNode === parameter
          f.required_positionals.fetch(i).type
        else
          keywords.fetch(parameter.name).type
        end
      end + [f.return_type]
      raise unless types.size == previous[owner].size
      types.zip(previous[owner]).each do |orig,type|
        next if orig.to_s == type
        raise unless orig.to_s == "untyped" && Inventory.concrete?(type)
        edits[r[:file]] << [orig.location.start_pos,orig.location.end_pos,"(#{type})"]
      end
    end
    edits.each do |file,list|
      text = File.read("#{base}/#{file}")
      raise "overlay conflict" unless text == File.read("#{sig}/#{file}")
      list.sort.reverse_each do |a,b,type|
        raise unless text[a...b] == "untyped"
        text[a...b] = type
      end
      RBS::Parser.parse_signature(text)
      File.write("#{sig}/#{file}",text)
    end
    updated = {}
    Dir.mktmpdir do |copy|
      %w[app test Steepfile].each { FileUtils.cp_r("#{app}/#{_1}",copy) }
      prepared.checked_files.each { File.write("#{copy}/#{_1}",prepared.source(_1)) }
      Dir.mkdir("#{copy}/sig")
      FileUtils.cp_r(sig,"#{copy}/sig/sigfactory")
      hit = cache.key?(previous)
      notes,calls,results,positions = cache.fetch(previous) do
        project = Sigfactory::Project.open(copy)
        project.reading(libs)
        notes = project.diagnostics.map { |d,_| d.to_s.gsub(copy,".") }.sort
        paths = project.checked_files
        calls = project.calls(paths).select { %w[perform_later perform_now perform perform_all_later].include?(_1.name) }
        results = project.results(paths)
        positions = project.call_files(paths).flat_map do |f|
          raise unless f["status"] == "typed"
          f["calls"].map { [[f["path"],*_1.values_at("start","end","method_name")],_1["kind"],_1["return_type"]] }
        end
        raise unless project.failed.empty?
        payload = [notes,calls,results,positions]
        cache[previous] = payload unless ENV["NO_CACHE"]
        payload
      end
      raise unless calls.all? { _1.name == "perform_later" && targets.key?(_1.receiver_type.to_s[/\Asingleton\((::[\w:]+)\)\z/,1]) }
      evidence = {}
      targets.each do |owner,r|
        incoming = calls.select { _1.receiver_type == "singleton(#{owner})" }
        params = r[:node].parameters&.compact_child_nodes || []
        if mode == "unknown" && !incoming.empty?
          pos,kw = params.partition { Prism::RequiredParameterNode === _1 }
          incoming << incoming.first.with(arguments:pos.map { ["send","untyped"] },
            keywords:kw.to_h { [_1.name.to_s,"untyped"] })
        elsif mode.start_with?("unknown-") && !incoming.empty?
          name = mode == "unknown-label" ? "label" : "audit"
          if params.any? { _1.name.to_s == name }
            incoming << incoming.first.with(keywords:incoming.first.keywords.merge(name=>"untyped"))
          end
        end
        engine = ENV["KEYWORD_FLOW"] ? DeliveryKeywords : DeliveryDomains
        types = engine.derive(params,incoming,models)
        answer = baseline.fetch(owner).dup
        types.each_with_index { |v,i| answer[i] = v if v && answer[i] == "untyped" }
        body = results.select { _1.owner == owner && !_1.singleton && _1.name == "perform" && _1.path == r[:path] }
        raise unless body.one?
        value = body.first.body.to_s
        if answer.last == "untyped" && body.first.returns.empty? && value.match?(/\A::(?:String|Integer|Array\[::[\w:]+\])\z/)
          answer[-1] = value
        end
        exits = nil
        if ENV["JOB_OUTCOMES"] && baseline[owner].last == "untyped"
          exits = JobOutcomes.new(r,positions).result(r[:node])
          answer[-1] = exits[:type] || baseline[owner].last
        end
        updated[owner] = answer
        evidence[owner] = {exits:,incoming:incoming.map(&:to_h),body:body.first.to_h}
      end
      baseline_calls ||= positions
      raise unless baseline_calls.map(&:first).tally == positions.map(&:first).tally
      stable = previous == updated
      snapshot = {mode:,hit:,stable:,previous:,updated:,evidence:,notes:,positions:}
      snapshots << snapshot
      File.write("#{path}/check.json",JSON.pretty_generate(snapshot))
      p [mode,stable,previous.values.flatten.count { Inventory.concrete?(_1) },positions.count { _1[1]=="typed" },notes.size]
      if stable
        raise unless notes == snapshots.first[:notes]
        typed = ->(rows) { rows.select { _1[1] == "typed" }.map(&:first).tally }
        current = typed.call(positions)
        raise unless typed.call(baseline_calls).all? { |k,n| current.fetch(k,0) >= n }
      end
    end
    break if updated == previous
    previous = updated
  end
end
stable = snapshots.select { _1[:stable] }
raise unless stable.first[:previous] == stable.last[:previous]
File.write("#{out}/stable.json",JSON.pretty_generate({verified:false,stable:,hits:snapshots.count { _1[:hit] },iterations:snapshots.length,overlay:,requires:seed["requires"],
  note:"unknown adds an open producer at every perform input, only stable snapshots are candidates"}))
