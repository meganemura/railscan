# frozen_string_literal: true
ENV["SIGFACTORY_CHECKER"] = ARGV.fetch(0)
require "test_helper"
require_relative "option_storage"
require_relative "option_stability"
require_relative "option_phase_case"
Dir.mktmpdir do |dir|
  Shop.copy(dir,database:true)
  FileUtils.remove_entry(File.join(dir,"sig"))
  src = OptionPhaseCase::SOURCE
  path = "app/models/filters.rb"
  File.write(File.join(dir,path),src)
  File.open(File.join(dir,"config/sigfactory.rb"),"a") { _1.puts "Sigfactory.types_from_bodies = true" }
  status,out,err = Shop.sigfactory(dir,"rbs")
  raise out+err unless status.zero?
  file = File.join(dir,"sig/sigfactory/filters.rbs")
  raw = File.read(file)
  runner = <<~APP
    klass = Filters
    boot = Digest::SHA256.file(".sigfactory/facts.json").hexdigest
    readers = [:bucket,:ordering].to_h do |name|
      entry = klass.instance_method(name)
      raise unless entry.owner == klass && entry.source_location.first == File.expand_path(#{path.inspect})
      raise unless klass.allocate.public_send(name).nil?
      [name,entry.source_location[1]]
    end
    raise unless klass.method(:new).owner == Class && klass.instance_method(:initialize).owner == klass
    puts JSON.generate(boot:boot,readers:readers,values:[klass.section,klass.priority])
  APP
  output,ok = Open3.capture2e(Shop::UNBUNDLED,RbConfig.ruby,"bin/rails","runner",runner,chdir:dir,unsetenv_others:true)
  raise output unless ok
  facts = JSON.parse(output.lines.last)
  boot = facts.fetch("boot")
  puts JSON.generate(raw:,facts:)
  candidate = raw
  fresh = nil
  all_edges = []
  stages = [:base,:domain,:literal]
  stages.concat([:storage,:reopened]) if ENV["STORAGE"]
  stages.each do |stage|
    project = Shop.project(dir)
    project.returning_nil(true)
    paths = [path]
    raise unless project.without_nil(paths).empty?
    calls = project.calls(paths)
    puts JSON.generate(stage:,candidate:,calls:calls.map(&:to_h),diagnostics:project.diagnostics(paths).map { |d,_| [d.line,d.message] },
      results:project.results(paths).map(&:to_h),failed:project.failed.keys)
    break if stage == stages.last
    if stage == :storage
      File.write(file,candidate = fresh)
      next
    end
    if stage == :literal
      builder = RBS::DefinitionBuilder.new(env:RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names)
      joins = OptionStorage.join(src,boot,all_edges,all_edges.map { _1[:start] },builder,closed:true)
      raise unless joins.size == 2
      puts JSON.generate(joins:)
      fresh = candidate
      rule = ENV["GENERIC"] ? :generic : :emit
      candidate = OptionStorage.public_send(rule,fresh,joins,boot:,source:src) or raise
      File.write(file,candidate)
      next
    end
    candidate = raw
    {bucket:["section","bucket"],ordering:["priority","sort"]}.each do |reader,(method,key)|
      node = Prism.parse(src).value.breadth_first_search { |n| Prism::CallNode === n && n.name == reader }
      sites = calls.select { _1.line == node.location.start_line }
      raise unless sites.any? { _1.reached == ["::Filters##{reader}"] } && sites.any? { _1.reached == ["::Filters.new"] }
      edge = {boot:,sha:Digest::SHA256.hexdigest(src),owner:"Filters",start:node.location.start_offset,
        end:node.location.end_offset,targets:["Class#new","Filters#initialize","Filters##{reader}"],
        reader:facts["readers"].fetch(reader.to_s),exact:true,only_write:true}
      core = {standard:true,boot:,id:RUBY_DESCRIPTION}
      edge = OptionStability.inspect_edge(src,edge,core) or raise
      raise unless edge[:stable] == [0,key]
      edge = edge.merge(literal_unchanged:false) if stage == :base
      all_edges << edge if stage == :domain
      proof = OptionPhase.derive(src,boot,edge) or raise
      puts JSON.generate(proof:)
      candidate = candidate.sub(/(def self\.#{method}: .* -> )untyped$/) { $1+"("+proof[:result]+")" }
    end
    File.write(file,candidate)
  end
end
