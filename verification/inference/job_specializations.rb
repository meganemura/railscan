# frozen_string_literal: true
require "sigfactory"
require_relative "job_inverse"
require "tmpdir"
require "fileutils"
require File.expand_path("verification/derive/inventory")

def projection(row,calls,attrs)
  node = row[:node].body
  return unless Prism::StatementsNode === node
  tail = node.body.last
  return unless Prism::CallNode === tail && tail.name == :pluck && !tail.block && !tail.safe_navigation?
  args = tail.arguments&.arguments
  return unless args&.one? && Prism::SymbolNode === args.first && Prism::CallNode === tail.receiver
  loc = tail.receiver.location
  hit = calls.select do |(path,a,b,name),kind,_|
    path == row[:path] && kind == "typed" && name == tail.receiver.name.to_s &&
      a.values_at("line","column") == [loc.start_line,loc.start_character_column] &&
      b.values_at("line","column") == [loc.end_line,loc.end_character_column]
  end
  return unless hit.one?
  model = hit.first.last.to_s[/\A::([\w:]+)::ActiveRecord_Relation\z/,1]
  facts = attrs.select { _1["model"] == model && _1["column"] == args.first.unescaped && _1["nullable"] == false }
  return unless facts.one?
  {type:"::Array[::#{facts.first.fetch('reads')}]",relation:hit.first,attribute:facts.first,
   requires:"ordinary fresh SQL pluck, no async, joined aliases, stale records or custom projections; registered deserialize on non-null data"}
end

root,trial,out,attr_file,base = ARGV
attrs = JSON.parse(File.read(attr_file))
attrs.each do |a|
  [[:path,:sha],[:cast_file,:cast_sha]].each do |file,digest|
    next unless a[file.to_s]
    raise unless Digest::SHA256.file("#{root}/#{a[file.to_s]}").hexdigest == a[digest.to_s]
  end
end
raise if File.exist?(out)
data = JSON.parse(File.read("#{trial}/jobs.json"))
base ||= "#{root}/sig/sigfactory"
params = "#{trial}/sig"
Dir.mkdir(out)
target = "#{out}/sig"
FileUtils.cp_r(params,target)
jobs = data["boot"]["jobs"]
entries = []
enqueue = "#{out}/api"
final = "#{out}/caller"
inverse = "#{out}/inverse"
reports = [base,params,target,enqueue,final,inverse].map do |sig|
  if sig == enqueue
    FileUtils.cp_r(target,enqueue)
    api = "#{enqueue}/active_job/enqueuing/class_methods.rbs"
    old = File.read(api)
    contract = old.sub(/(def perform_later: .* -> )untyped$/, '\1(instance | false)')
    raise if contract == old
    RBS::Parser.parse_signature(contract)
    File.write(api,contract)
    FileUtils.cp_r(enqueue,final)
    entries << {owner:"::ActiveJob::Enqueuing::ClassMethods",api:contract,original:old,
                requires:"stock job_or_instantiate, enqueue and callbacks, normal completion; abort returns false"}
  end
  Dir.mktmpdir do |copy|
    %w[app test Steepfile].each { FileUtils.cp_r("#{root}/#{_1}",copy) }
    if data["variant"] == "unknown"
      File.write("#{copy}/app/services/unresolved_input.rb","class UnresolvedInput; def deliver(value) = DispatchJob.perform_later(value); end\n")
    end
    data["sources"].each { |path,digest| raise unless Digest::SHA256.file("#{copy}/#{path}").hexdigest == digest }
    Dir.mkdir("#{copy}/sig")
    FileUtils.cp_r(sig,"#{copy}/sig/sigfactory")
    project = Sigfactory::Project.open(copy)
    project.reading(Sigfactory::Facts.load("#{root}/.sigfactory/facts.json").libraries.loaded)
    notes = project.diagnostics.map { |d,_| d.to_s.gsub(copy,".") }.sort
    calls = project.call_files(project.checked_files).flat_map do |f|
      raise unless f["status"] == "typed"
      f["calls"].map { [[f["path"],*_1.values_at("start","end","method_name")],_1["kind"],_1["return_type"]] }
    end
    raise unless project.failed.empty?
    defs = Inventory.measure(copy,sig)
    entries.concat(PredicateDomain.apply(defs,final,inverse)) if sig == final
    if sig == enqueue
      results = project.results(project.checked_files)
      defs.each do |r|
        next unless r[:types]&.last == "untyped" && r[:key][1] == :instance
        owner,_,name = r[:key]
        found = results.select { _1.owner == owner && _1.name == name.to_s && !_1.singleton }
        next unless found.one? && found.first.returns.empty?
        body = found.first.body.to_s
        next unless jobs.keys.any? { body == "(#{_1} | false)" || body == "(false | #{_1})" }
        node = r[:node].body
        next unless Prism::StatementsNode === node && Prism::CallNode === node.body.last && node.body.last.name == :perform_later
        loc = r[:member].overloads.first.method_type.type.return_type.location
        path = "#{final}/#{r[:file]}"
        text = File.read(path)
        raise unless text[loc.start_pos...loc.end_pos] == "untyped"
        text[loc.start_pos...loc.end_pos] = body
        RBS::Parser.parse_signature(text)
        File.write(path,text)
        entries << {site:r[:site],path:r[:path],decl:r[:decl],body:found.first.to_h,via:"perform_later"}
      end
    end
    if sig == params
      results = project.results(project.checked_files)
      defs.each do |r|
        owner,kind,name = r[:key]
        next unless jobs.key?(owner) && name == :perform && kind == :instance
        next unless r[:types].size == 2 && Inventory.concrete?(r[:types].first) && r[:types].last == "untyped"
        original = data["rows"]["methods"].find { _1["owner"] == owner && _1["name"] == "perform" }
        next unless original && original["reason"].to_s.include?("ActiveJob::Execution#perform")
        found = results.select { _1.owner == owner && _1.name == "perform" && !_1.singleton }
        next unless found.one? && found.first.returns.empty?
        body = found.first.body.to_s
        rule = projection(r,calls,attrs) if body == "::Array[untyped]"
        body = rule[:type] if rule
        next unless body.match?(/\A::(?:String|Array\[::[\w:]+\])\z/)
        loc = r[:member].overloads.first.method_type.type.return_type.location
        path = "#{target}/#{r[:file]}"
        text = File.read(path)
        raise unless text[loc.start_pos...loc.end_pos] == "untyped"
        text[loc.start_pos...loc.end_pos] = body
        RBS::Parser.parse_signature(text)
        File.write(path,text)
        entries << {original:,rule:,body_type:body,entry:jobs[owner],body:found.first.to_h,decl:r[:decl]}
      end
    end
    p [sig,Inventory.summary(defs),notes.size,calls.size,calls.count { _1[1] == "typed" }]
    {slots:defs.map { _1.values_at(:path,:site,:key,:types) },calls:,notes:,summary:Inventory.summary(defs),jobs:defs.select { jobs.key?(_1[:key].first) }.map { _1.except(:member,:node) }}
  end
end
reports.each do |r|
  raise unless reports.first[:calls].map(&:first).tally == r[:calls].map(&:first).tally
  raise unless r[:slots].size == reports.first[:slots].size
  reports.first[:slots].zip(r[:slots]).each do |a,b|
    raise unless a.take(3) == b.take(3)
    Array(a.last).each_with_index { |t,i| raise if Inventory.concrete?(t) && t != b.last[i] }
  end
  typed = ->(x) { x[:calls].select { _1[1] == "typed" }.map(&:first).tally }
  raise unless typed.call(reports.first).all? { |k,n| typed.call(r).fetch(k,0) >= n }
  raise unless r[:notes] == reports.first[:notes]
end
File.write("#{out}/normal.json",JSON.pretty_generate({verified:false,reports:,entries:,
  requires:["only jobs entered under boot-validated domains", "stock execution, stable overrides and normal completion"],
  excluded:"perform specialization does not type enqueue, base perform, perform_now, wrappers or the async framework"}))
