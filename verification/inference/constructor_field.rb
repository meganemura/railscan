# frozen_string_literal: true
require_relative "aligned_exit"

module ConstructorField
  module_function
  def join(pair,c)
    return unless pair
    decl,t = pair
    m = /\A::(.+)::_Record#(\w+)\z/.match(decl) or return
    return unless /\A::[A-Z]\w*(?:::[A-Z]\w*)*\z/.match?(t)
    states = %w[_Record _Unsaved].map { c[["#{m[1]}::#{_1}","instance",m[2]]] }
    return unless states.all? && states.first[:types]==[t] && states.last[:types]==[t+"?"]
    [t+"?",states]
  end

  def field(top)
    defs = top.body.body.grep(Prism::DefNode).select { _1.name==:initialize && !_1.receiver }
    return unless defs.one?
    fn = defs.first
    return unless fn.parameters&.requireds&.one? && fn.body&.body&.one?
    arg = fn.parameters.requireds.first.name
    write = fn.body.body.first
    return unless Prism::InstanceVariableWriteNode === write && Prism::LocalVariableReadNode === write.value && write.value.name==arg
    field = write.name.to_s.delete_prefix("@")
    return unless top.body.body.any? { _1.slice=="attr_reader :#{field}" }
    return if top.breadth_first_search { |n| !n.equal?(write) && n.respond_to?(:name) && [write.name,:"#{field}=", :attr_writer,:attr_accessor,:instance_variable_set].include?(n.name) }
    [arg,field]
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,aligned,file,out = ARGV
  raise if File.exist?(out)
  data = JSON.parse(File.read(ledger))
  path = "app/models/#{file}.rb"
  source = File.read(File.join(app,path))
  raise unless Digest::SHA256.hexdigest(source)==data["sources"][path]
  top = Prism.parse(source).value.statements.body.grep(Prism::ClassNode).fetch(0)
  owner = top.constant_path.slice
  arg,field = ConstructorField.field(top)
  raise unless field
  c = AlignedExit.contracts(root)
  align = JSON.parse(File.read(aligned)).to_h { |r| [r["path"],r] }
  edges = []
  Dir.glob("{app,lib,test,config,db}/**/*.rb",base:app).sort.each do |p|
    src = File.read(File.join(app,p))
    next unless src.include?(owner.split("::").last)
    tree = Prism.parse(src)
    raise unless tree.success?
    tree.value.breadth_first_search do |n|
      if Prism::CallNode === n && [:allocate,:new].include?(n.name) && n.receiver&.slice&.split("::")&.last==owner.split("::").last
        raise unless n.name==:new && n.receiver.slice==owner && n.arguments.arguments.one? && !n.block
        sha = Digest::SHA256.hexdigest(src)
        raise unless sha==align.dig(p,"sha") && data["sources"][p]==sha
        pair = AlignedExit.lookup(n.arguments.arguments.first,AlignedExit.index(align[p]["pairs"]))
        result = ConstructorField.join(pair,c) or raise
        edges << [p,sha,n.location.start_offset,pair,result]
      end
      false
    end
  end
  types = edges.map { _1.last.first }.uniq
  raise unless types.one?
  t = types.first
  sig = File.read(File.join(root,file+".rbs"))
  raise unless sig.lines[1].split[1]=="::"+owner
  project_reader = ENV["PROJECT_READER"]=="1"
  (project_reader ? ["initialize",field] : ["initialize"]).each do |name|
    key = [owner,"instance",name]
    raise if data["evidence"].any? { _1["key"]==key }
    lines = sig.lines.map(&:chomp).grep(/^  def #{Regexp.escape(name)}: /)
    raise unless lines.one?
    before = lines.first
    after = name=="initialize" ? before.sub("(untyped #{arg})","(#{t} #{arg})") : before.sub(/ -> untyped$/," -> #{t}")
    raise if before==after
    puts after
    sig = sig.sub(before) { after }
    data["evidence"] << {"key"=>key,"boot"=>data["boot"],"before"=>before,"after"=>after,
      "origin"=>{path:,sha:data["sources"][path],edges:,field:,type:t,project_reader:,
        assumes:"closed constructors, no aliases, subclasses, external or reflective writes or alternate allocation. Ordinary AR reader for persisted and unsaved states. Withdraw on caller set, dispatch, column, writer, initialization or source change."}}
  end
  sig = sig.sub(/^  def initialize:/,"  @#{field}: #{t}\n  def initialize:")
  RBS::Parser.parse_signature(sig)
  FileUtils.mkdir_p(File.dirname(File.join(out,file)))
  File.write(File.join(out,file+".rbs"),sig)
  File.write(out+".json",JSON.generate(data))
end
