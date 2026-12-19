# frozen_string_literal: true
require_relative "aligned_exit"

module CurrentWriter
  module_function
  def setter(fn,field)
    return unless fn.parameters&.requireds&.one? && fn.parameters.compact_child_nodes.one?
    arg = fn.parameters.requireds.first.name
    return unless Prism::StatementsNode === fn.body && fn.body.body.size==2
    sup,branch = fn.body.body
    return unless sup.slice=="super(#{arg})" && Prism::IfNode === branch &&
      branch.predicate.slice=="#{arg}.present?" && !branch.subsequent && branch.statements.body.one?
    w = branch.statements.body.first
    return unless Prism::CallNode === w && w.attribute_write? && Prism::SelfNode === w.receiver && w.arguments.arguments.one?
    rhs = w.arguments.arguments.first
    return unless Prism::CallNode === rhs && rhs.slice=="#{field}.#{rhs.name}"
    [arg.to_s,w.name.to_s,rhs.name.to_s]
  end

  def entry(fn,w,owner,c)
    return unless fn && fn.body.body.first.equal?(w) && w.arguments&.arguments&.one?
    v = w.arguments.arguments.first
    return unless Prism::LocalVariableReadNode === v && fn.parameters&.requireds&.one? &&
      fn.parameters.requireds.first.name==v.name
    key = [owner,"instance",fn.name.to_s]
    t = c.find { _1["key"]==key } or return
    m = /\((::[A-Z]\w*(?:::[A-Z]\w*)*) #{v.name}\)/.match(t.fetch("after")) or return
    [m[1],key,Digest::SHA256.hexdigest(JSON.generate(t))]
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,boot,file,field,out = ARGV
  raise if File.exist?(out)
  data = JSON.parse(File.read(ledger))
  raise unless Digest::SHA256.file(boot).hexdigest==data["boot"]
  path = "app/models/#{file}.rb"
  src = File.read(File.join(app,path))
  raise unless Digest::SHA256.hexdigest(src)==data["sources"][path]
  top = Prism.parse(src).value.statements.body.first
  owner = top.constant_path.slice
  ns = JSON.parse(File.read(boot))["namespaces"].find { _1["name"]==owner }
  raise unless ns["superclass"]=="ActiveSupport::CurrentAttributes"
  generated = ns["generated_methods"].map { _1.values_at("name","singleton") }
  raise unless [[field,false],[field,true],[field+"=",true]].all? { generated.include?(_1) }
  fn = top.body.body.grep(Prism::DefNode).find { _1.name.to_s==field+"=" }
  arg,target,reader = CurrentWriter.setter(fn,field)
  raise unless generated.include?([target,false])
  writes = []
  Dir.glob("{app,test,lib,config,db}/**/*.rb",base:app).sort.each do |p|
    code = File.read(File.join(app,p))
    next unless code.include?(owner)
    tree = Prism.parse(code)
    raise unless tree.success?
    visit = lambda do |n,scope,method|
      scope = n.constant_path.slice if Prism::ClassNode === n || Prism::ModuleNode === n
      method = n if Prism::DefNode === n
      if Prism::CallNode === n && [owner,"::"+owner].include?(n.receiver&.slice)
        raise p if [:set,:attributes=,:instance,:send,:public_send].include?(n.name)
        if n.name.to_s==field+"="
          edge = CurrentWriter.entry(method,n,scope,data["evidence"]) or raise p
          sha = Digest::SHA256.hexdigest(code)
          raise unless data["sources"][p]==sha
          writes << [p,sha,n.location.start_offset,edge]
        end
      end
      n.compact_child_nodes.each { visit.call(_1,scope,method) }
    end
    visit.call(tree.value,nil,nil)
  end
  types = writes.map { _1.last.first }.uniq
  raise unless types.one?
  model = types.first
  c = AlignedExit.contracts(root)
  deps = ["","::_Record","::_Unsaved"].filter_map { c[[model.delete_prefix("::")+_1,"instance",reader]] }
  ret = deps.flat_map { _1[:types] }.map { _1.delete_suffix("?") }.uniq
  raise unless ret.one? && /\A::[A-Z]\w*(?:::[A-Z]\w*)*\z/.match?(ret.first)
  sig = File.read(File.join(root,file+".rbs"))
  [false,true].each do |singleton|
    [field,field+"="].each do |name|
      key = [owner,singleton ? "singleton" : "instance",name]
      raise if data["evidence"].any? { _1["key"]==key }
      before = sig.lines.map(&:chomp).find { _1.start_with?("  def #{singleton ? 'self.' : ''}#{name}: ") } or raise
      if name==field && !singleton && ENV["PROJECT_INSTANCE_READER"]!="1"
        (data["held_readers"] ||= []) << {key:,type:model+"?",writes:,reason:"state after super not tracked; retain full nullable diagnostic separately"}
        next
      end
      writer_result = singleton ? model : ret.first+"?"
      after = if name==field
        before.sub(/ -> untyped$/," -> #{model}?")
      else
        before.sub("(untyped #{arg})","(#{model} #{arg})").sub(/ -> untyped$/," -> #{writer_result}")
      end
      puts after
      sig = sig.sub(before) { after }
      data["evidence"] << {"key"=>key,"boot"=>data["boot"],"before"=>before,"after"=>after,
        "origin"=>{path:,sha:data["sources"][path],writes:,deps:,generated:,target:,reader:,
          assumes:"Rails generated assignment delegation returns the input, direct instance writer returns the branch result. No method_missing fallback for public custom writer. Reset clears storage without invoking custom setter. All explicit writes from stable closed callers. Assignment expression returns RHS. No aliases, bulk or reflective writes, default overrides or alternate dispatch. Withdraw on source set, boot, caller, reset or reader changes."}}
    end
  end
  RBS::Parser.parse_signature(sig)
  FileUtils.mkdir_p(out)
  File.write(File.join(out,file+".rbs"),sig)
  File.write(out+".json",JSON.generate(data))
end
