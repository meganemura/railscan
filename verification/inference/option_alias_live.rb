# frozen_string_literal: true
require_relative "option_ingress"
ENV["SIGFACTORY_CHECKER"] = ARGV.fetch(0)
require "test_helper"
require_relative "option_storage"
require_relative "option_alias"

source = OptionPhaseCase::SOURCE.sub(/    Filters.new.*\.bucket$/, <<~SRC).sub("def self.priority","def self.priority(flag)").sub(/    Filters.new.*\.ordering$/, <<~BODY)
    initial = Filters.new({bucket: "articles"})
    selected = initial
    initial = nil
    selected.bucket
SRC
    chosen = Filters.new({sort: "votes"})
    if flag
      chosen = Filters.new({sort: "age"})
    end
    chosen.ordering
BODY
if ENV["CARD_INPUT"]
  source = source.sub(/end\s*\z/, <<~APP)
    private_class_method :priority
    def self.latest
      priority(Order.first&.gift_wrap)
    end
    def self.blank
      priority(Order.new.gift_wrap?)
    end
    end
  APP
end
Dir.mktmpdir do |root|
  Shop.copy(root,database:true)
  FileUtils.remove_entry(File.join(root,"sig"))
  File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "Sigfactory.types_from_bodies = true" }
  path = "app/models/filters.rb"
  File.write(File.join(root,path),source)
  status,out,err = Shop.sigfactory(root,"rbs")
  raise out+err unless status.zero?
  file = File.join(root,"sig/sigfactory/filters.rbs")
  raw = File.read(file)
  boot = Digest::SHA256.file(File.join(root,".sigfactory/facts.json")).hexdigest
  runner = <<~APP
    raise unless Filters.method(:new).owner == Class && Filters.instance_method(:initialize).owner == Filters
    [:bucket,:ordering].each do |reader|
      m = Filters.instance_method(reader)
      raise unless m.owner == Filters && m.source_location.take(2) == [File.expand_path(#{path.inspect}),2]
    end
    raise unless [Filters.section,Filters.send(:priority,true),Filters.send(:priority,false)] == [:articles,:age,:votes]
  APP
  if ENV["CARD_INPUT"]
    runner += <<~APP
      raise if Order.equal?(Filters)
      object = Order.new
      methods = [:gift_wrap,:gift_wrap?].map { |name| [name,object.method(name).owner.name] }
      puts JSON.generate(owner:Order.name,methods:methods,values:[object.gift_wrap,object.gift_wrap?,Filters.latest,Filters.blank],
        private:Filters.singleton_class.private_method_defined?(:priority),type:Order.type_for_attribute("gift_wrap").class.name)
    APP
  end
  output,ok = Open3.capture2e(Shop::UNBUNDLED,RbConfig.ruby,"bin/rails","runner",runner,chdir:root,unsetenv_others:true)
  raise output unless ok
  puts output.lines.last if ENV["CARD_INPUT"]
  tree = Prism.parse(source).value
  inputs = []
  core = {boot:,id:RUBY_DESCRIPTION,standard:true}
  fresh = raw.dup
  {section: :bucket,priority: :ordering}.each do |method,name|
    node = tree.breadth_first_search { |n| Prism::CallNode === n && n.name == name }
    edge = {boot:,sha:Digest::SHA256.hexdigest(source),start:node.location.start_offset,end:node.location.end_offset,
      targets:["Class#new","Filters#initialize","Filters##{name}"],reader:2,owner:"Filters",only_write:true,exact:true}
    proof = OptionAlias.solve(source,method,edge,core) or raise
    inputs.concat(proof[:rows].map { _1[:phase][:edge] })
    puts JSON.generate(method:,proof:)
    fresh.sub!(/(def self\.#{method}: .* -> )untyped$/) { $1+"("+proof.fetch(:type)+")" }
  end
  builder = RBS::DefinitionBuilder.new(env:RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names)
  disjoint = {}
  if ENV["CARD_INPUT"]
    other = tree.breadth_first_search { |n| Prism::CallNode === n && n.name == :new && n.receiver&.slice == "Order" }
    disjoint[other.location.start_offset] = {boot:,source:Digest::SHA256.hexdigest(source),distinct:true,target:"::Order.new",id:"boot distinct"}
    puts JSON.generate(order:File.read(File.join(root,"sig/sigfactory/order.rbs")).lines.grep(/def gift_wrap[?]?:/))
  end
  joins = OptionStorage.join(source,boot,inputs,inputs.map { _1[:allocation] },builder,closed:true,disjoint:)
  raise unless joins.size == 2
  candidate = OptionStorage.generic(fresh,joins,boot:,source:) or raise
  phases = [raw,candidate]
  if ENV["INGRESS"]
    project = Shop.project(root)
    project.returning_nil(true)
    calls = project.calls([path]).map(&:to_h)
    model = JSON.parse(output.lines.last,symbolize_names:true)
    generated = File.read(File.join(root,"sig/sigfactory/order.rbs"))
    args = [source,boot,model,generated,calls,:priority]
    proof = OptionIngress.connect(*args,closed:true) or raise
    raise if OptionIngress.connect(*args,closed:false)
    raise if OptionIngress.connect(source,boot,model,generated,calls.reject { _1[:name].to_s == "gift_wrap" },:priority,closed:true)
    puts JSON.generate(ingress:proof)
    typed = candidate.sub("(untyped flag)","(#{proof[:type]} flag)")
    decl = RBS::Parser.parse_signature(typed).last.first.members.grep(RBS::AST::Members::MethodDefinition).select { _1.name == :priority && _1.kind == :singleton }
    raise unless decl.one? && decl.first.overloads.one?
    result = decl.first.overloads.first.method_type.type.return_type.to_s
    raise if result.include?("untyped")
    proof[:proof].each do |origin|
      typed = typed.sub(/(def self\.#{origin[:caller]}: .* -> )untyped$/) { $1+"("+result+")" }
    end
    RBS::Parser.parse_signature(typed)
    phases << typed
  end
  (phases+[raw]).each do |text|
    File.write(file,text)
    pjt = Shop.project(root)
    pjt.returning_nil(true)
    raise unless pjt.without_nil([path]).empty?
    puts JSON.generate(text:,calls:pjt.calls([path]).map(&:to_h),results:pjt.results([path]).map(&:to_h),
      diagnostics:pjt.diagnostics([path]).map { |d,_| [d.line,d.message] },failed:pjt.failed.keys)
  end
end
