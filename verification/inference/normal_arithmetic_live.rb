ENV["SIGFACTORY_CHECKER"] = ARGV.fetch(0)
require "test_helper"
require_relative "normal_arithmetic_case"
require_relative "normal_arithmetic"
require_relative "numeric_boundary"
require_relative "ready_projection"
Dir.mktmpdir do |root|
  Shop.copy(root,database:true)
  FileUtils.remove_entry(File.join(root,"sig"))
  File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "Sigfactory.types_from_bodies = true" }
  path = "app/models/window.rb"
  source = ArithmeticCase::SOURCE
  if ENV["READY"]
    source = source.sub(/end\s*\z/, <<~APP)
      def self.cold = allocate
      def self.first_page
        Window.new("1").page
      end
      def self.advance
        Window.new("2").page + 1
      end
      end
    APP
  end
  File.write(File.join(root,path),source)
  status,out,err = Shop.sigfactory(root,"rbs")
  raise out+err unless status.zero?
  file = File.join(root,"sig/sigfactory/window.rbs")
  boot = Digest::SHA256.file(File.join(root,".sigfactory/facts.json")).hexdigest
  raw = File.read(file)
  puts JSON.generate(raw:)
  pjt = Shop.project(root)
  pjt.returning_nil(true)
  calls = pjt.calls([path])
  puts JSON.generate(calls:calls.map(&:to_h),diagnostics:pjt.diagnostics([path]).map { |d,_| [d.line,d.message] })
  tree = Prism.parse(source).value
  call = tree.breadth_first_search { |n| Prism::CallNode === n && n.name == :consume }
  seen = calls.select { _1.name.to_s == "consume" }
  raise unless seen.one? && seen.first.reached == ["::Window#consume"] && raw.include?("private def consume:")
  digest = Digest::SHA256.hexdigest(source)
  site = {boot:,sha:digest,start:call.location.start_offset,end:call.location.end_offset,target:seen.first.reached,complete:true}
  inputs = {}
  nodes = [call]
  nodes.each do |node|
    nodes.concat(node.compact_child_nodes)
    next unless Prism::CallNode === node && %i[page size].include?(node.name)
    hits = calls.select { _1.name.to_s == node.name.to_s && _1.line == node.location.start_line }
    raise unless hits.one? && hits.first.reached == ["::Window##{node.name}"]
    inputs[[node.location.start_offset,node.location.end_offset,node.name]] = {
      sha:digest,boot:,id:node.name,complete:true,type:node.name == :page ? "::Integer?" : "::Integer",
      target:hits.first.reached,premise:"standard scalar conversion, closed writes, no reader override"}
  end
  builder = RBS::DefinitionBuilder.new(env:RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names)
  proof = NormalArithmetic.argument(source,boot,site,inputs,builder) or raise
  puts JSON.generate(proof:)
  type = proof[:argument]
  candidate = raw.sub("private def consume: (untyped value)","@offset: #{type}?\n  private def consume: (#{type} value)")
    .sub(/(def offset: .* -> )untyped$/) { $1+type+"?" }
    .gsub(/(def (?:consume|start): .* -> )untyped$/) { $1+type }
  if ENV["PROTOCOL"]
    env = RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names
    entries = %w[::Integer ::String ::NilClass].to_h { [_1,{type:_1,boot:,id:_1,standard:true,exact:true}] }
    boundary = NumericBoundary.derive(source,boot,env,entries,entries.keys,closed:true) or raise
    puts JSON.generate(boundary:)
    candidate = candidate.sub("def initialize: (untyped value)","def initialize: (#{boundary[:contract]} value)")
    candidate = candidate.sub("  def page:", "  @page: #{boundary[:storage]}\n  def page:") unless candidate.include?("@page:")
    if ENV["READY"]
      runner = <<~APP
        raise unless Window.method(:new).owner == Class && Window.instance_method(:initialize).owner == Window
        reader = Window.instance_method(:page)
        raise unless reader.owner == Window && reader.source_location.take(2) == [File.expand_path(#{path.inspect}),2]
        raise unless Window.first_page == 1 && Window.advance == 3 && Window.cold.page.nil?
      APP
      output,status = Open3.capture2e(Shop::UNBUNDLED,RbConfig.ruby,"bin/rails","runner",runner,chdir:root,unsetenv_others:true)
      raise output unless status.success?
      allocation = {boot:,source:digest,owner:"Window",reader:"page",line:2,complete:true,normal:true,standard:true,no_mutation:true}
      projection = ReadyProjection.emit(candidate,source,boot,boundary,allocation) or raise
      candidate = projection[:text]
      if ENV["CLOSE_RETURNS"]
        File.write(file,candidate)
        check = Shop.project(root)
        check.returning_nil(true)
        closed = ReadyProjection.close_returns(projection,source,check.results([path]).map(&:to_h),check.calls([path]),check.diagnostics([path]).map { |d,_| d.line })
        raise unless check.failed.empty?
        puts JSON.generate(closed:)
        candidate = closed[:text]
      end
    end
    if ENV["PUBLIC_READER"]
      candidate = candidate.sub(/(def page: .* -> )untyped$/) { $1+boundary[:storage] }
    end
  end
  candidate = candidate.sub("  @offset: ::Integer?\n","") if raw.include?("@offset:")
  RBS::Parser.parse_signature(candidate)
  [candidate,raw].each do |text|
    File.write(file,text)
    project = Shop.project(root)
    project.returning_nil(true)
    raise unless project.without_nil([path]).empty?
    puts JSON.generate(text:,results:project.results([path]).map(&:to_h),calls:project.calls([path]).map(&:to_h),
      diagnostics:project.diagnostics([path]).map { |d,_| [d.line,d.message] },failed:project.failed.keys)
  end
end
