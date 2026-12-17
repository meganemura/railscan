require "sigfactory"
require_relative "delivery_positions"
require_relative "array_reader"
require_relative "projection_inputs"
require_relative "public_projection"
require_relative "nullable_reader"
require_relative "option_domain"
require_relative "controller_page"
require "fileutils"
require "tmpdir"

# Accept only the explicit framework boundary, independent of results.json.
# Parent diagnostics remain visible. No assumption that observed sends
# exhaust external or historical producers outside the conditional scenario.
class DeliveryState
  attr_reader :rows,:jobs,:parent,:models,:facts,:base
  def initialize(root,controllers:false)
    @root = root
    @base = "#{root}/sig/sigfactory"
    @facts = JSON.parse(File.read("#{root}/.sigfactory/facts.json"))
    manifest = facts.fetch("inputs").fetch("files")
    paths = Dir.glob("#{root}/app/**/*.rb").map { _1.delete_prefix("#{root}/") }.sort
    raise "application population mismatch" unless manifest.keys.grep(%r{\Aapp/.*\.rb\z}).sort == paths
    paths.each { |path| raise "stale #{path}" unless Digest::SHA256.file("#{root}/#{path}").hexdigest == manifest.fetch(path) }
    @storage = DeliveryPositions.declarations(base)
    @rows = Inventory.measure(root,base)
    @models = facts.fetch("models").map { "::#{_1.fetch('name')}" }
    @spaces = facts.fetch("namespaces").group_by { _1["name"] }
    if controllers
      @signatures = Inventory.index(base)
      @jobs = {}
      return
    end
  end

  def render(dir,state)
    FileUtils.cp_r(base,dir)
    edits = Hash.new { |h,k| h[k] = [] }
    rows.each do |r|
      next unless r[:member]
      owner,kind,name = r[:key]
      next unless kind == :instance
      f = r[:member].overloads.first.method_type.type
      f.required_keywords.each do |key,slot|
        t = state[[owner,:projection,[name,key]]]
        edits[r[:file]] << [slot.type.location,t] if t
      end
      if name == :initialize && state.key?([owner,:constructor,0])
        f.required_positionals.each_with_index do |slot,i|
          t = state[[owner,:constructor,i]]
          edits[r[:file]] << [slot.type.location,t] if t
        end
      end
      if name == :perform
        slots = f.required_positionals + f.required_keywords.values + f.optional_keywords.values
        slots.each_with_index do |p,i|
          next unless (type = state[[owner,:arg,i]])
          edits[r[:file]] << [p.type.location,type]
        end
      end
      if (type = state[[owner,:forward,name]])
        edits[r[:file]] << [f.required_positionals.fetch(0).type.location,type]
      end
      if (type = state[[owner,:return,name]])
        edits[r[:file]] << [f.return_type.location,type]
      end
    end
    state.each do |(owner,kind,name),type|
      if kind == :reader
        path,method = @signatures.fetch([owner,:instance,name]).first
        edits[path] << [method.overloads.first.method_type.type.return_type.location,type]
      end
      next unless kind == :ivar
      r = jobs.dig(owner,:row) || rows.find { _1[:key] == [owner,:instance,:initialize] }
      r ||= rows.find { _1[:key].take(2) == [owner,:instance] && _1[:member] }
      edits[r[:file]] << [r[:member].location,"#{name}: #{type}\n  ",:insert]
    end
    edits.each do |file,list|
      path = "#{dir}/#{file}"
      text = File.read(path)
      list.sort_by { |loc,*| loc.start_pos }.reverse_each do |loc,type,insert|
        if insert
          raise if text.match?(/^\s*#{Regexp.escape(type.split(':').first)}:/)
          text.insert(loc.start_pos,type)
        else
          raise unless text[loc.start_pos...loc.end_pos] == "untyped"
          text[loc.start_pos...loc.end_pos] = "(#{type})"
        end
      end
      RBS::Parser.parse_signature(text)
      File.write(path,text)
    end
  end
end

class DeliveryState
  def option_domains(positions,bodies)
    OptionDomain.solve(@root,rows,@spaces,@storage,@signatures,positions,bodies)
  end

  def contexts(positions)
    PublicProjection.solve(rows,@spaces,facts.fetch("models"),@signatures,positions)
  end
end

if $PROGRAM_NAME == __FILE__
  root,out,mode = ARGV
  raise unless %w[control combined].include?(mode)
  root = File.realpath(root)
  Dir.mkdir(out)
  isolated = %w[control controllers combined].include?(mode)
  flow = DeliveryState.new(root,controllers:isolated)
  libs = Sigfactory::Facts.load("#{root}/.sigfactory/facts.json").libraries.loaded
  boot_path = ENV["DELIVERY_SNAPSHOT"]
  if boot_path
    snapshot = JSON.parse(File.read(boot_path),symbolize_names:true).transform_values { _1.transform_keys(&:to_s) }
    boot_sha = Digest::SHA256.file(boot_path).hexdigest
  end
  state = {}
  seen = []
  loop do
    raise "cycle" if seen.include?(state) || seen.size > 24
    seen << state
    dir = "#{out}/#{seen.size-1}"
    Dir.mkdir(dir)
    flow.render("#{dir}/sig",state)
    report = Dir.mktmpdir do |copy|
      (isolated ? %w[app test extras lib Steepfile] : %w[app test Steepfile]).each { FileUtils.cp_r("#{root}/#{_1}",copy) if File.exist?("#{root}/#{_1}") }
      Dir.mkdir("#{copy}/sig")
      FileUtils.cp_r("#{dir}/sig","#{copy}/sig/sigfactory")
      if isolated
        Dir.children("#{root}/sig").each do |entry|
          FileUtils.cp_r("#{root}/sig/#{entry}","#{copy}/sig") unless entry == "sigfactory"
        end
      end
      project = Sigfactory::Project.open(copy)
      project.reading(libs)
      notes = project.diagnostics.map { |d,_| d.to_s.gsub(copy,".") }.sort
      paths = project.checked_files
      missing = flow.rows.map { _1[:path] }.uniq - paths
      raise "missing source" unless missing.empty?
      positions = project.call_files(paths).flat_map do |file|
        raise unless file["status"] == "typed"
        file["calls"].map { [[file["path"],*_1.values_at("start","end","method_name")],*_1.values_at("kind","method_decls","return_type")] }
      end
      raise unless project.failed.empty?
      if isolated
        updated,evidence = mode == "control" ? [{},[]] : flow.controller_fields(positions)
        if mode == "combined"
          alternatives = [updated]
          [flow.option_domains(positions,project.results(paths)),flow.contexts(positions)].each do |values,proof|
            alternatives << values
            evidence.concat(proof)
          end
          updated = {}
          alternatives.flat_map(&:keys).uniq.each do |key|
            values = alternatives.filter_map { _1[key] }.uniq
            if values.size == 1
              updated[key] = values.first
            else
              evidence << {key:,values:,held:"conflicting conditional proposals"}
            end
          end
        end
      end
      checked = paths.sort.to_h { |p| [p,Digest::SHA256.file(File.join(copy,p)).hexdigest] } if isolated
      summary = Inventory.summary(Inventory.measure(root,"#{dir}/sig"))
      p [seen.size,summary,positions.count { _1[1] == "typed" },notes.size,updated]
      {checker:project.class.name,notes:,positions:,summary:,evidence:,state:state.to_a,updated:updated.to_a,
       facts_sha:Digest::SHA256.file("#{root}/.sigfactory/facts.json").hexdigest,
       sources:flow.rows.to_h { [_1[:path],_1[:sha]] }, parent:flow.parent,mode:,boot_sha:,verified:false,requires:isolated ? ["ordinary controllers, all writes visible, no overriding or hidden mutation"] : ["stable ActiveJob dispatch, closed historical and external delivery contract",
       "complete task inventory, unchanged scope and iteration binding, normal find_each over persisted rows, standard scalar find, callback continuation once, observers preserve arguments, no hidden callbacks, all storage writes visible, no alias writes, no binding or captured local mutation, standard GlobalID serialization and typed body contracts"],
       **(isolated ? {checked:checked} : {}),
       revoke:"replay from original RBS on any source, facts, producer, contract or checker change"}
    end
    File.write("#{dir}/report.json",JSON.pretty_generate(report))
    next_state = report[:updated].to_h
    break if state == next_state
    state = next_state
  end
end
