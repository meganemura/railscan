# frozen_string_literal: true
require_relative "memo_scope"
root,base,ledger,out = ARGV
data = JSON.parse(File.read(ledger))
raise if File.exist?(out)
FileUtils.mkdir_p(out)
writes = Hash.new { |h,k| h[k]=[] }
units = []
data.fetch("sources").each do |path,sha|
  next unless path.end_with?(".rb")
  file = File.join(root,path)
  raise path unless Digest::SHA256.file(file).hexdigest == sha
  tree = Prism.parse_file(file)
  raise path unless tree.success?
  nodes = [tree.value]
  nodes.each do |n|
    nodes.concat(n.compact_child_nodes)
    writes[n.name] << n if n.type.to_s.start_with?("instance_variable_") && !Prism::InstanceVariableReadNode.===(n)
  end
  next unless path.start_with?("app/models/","app/controllers/")
  rel = path.sub(%r{\Aapp/(models|controllers)/(concerns/)?},"").sub(/\.rb$/,".rbs")
  sig = File.join(base,"sig/sigfactory",rel)
  next unless File.file?(sig)
  text = File.read(sig)
  tree.value.statements.body.each do |cls|
    next unless (Prism::ClassNode === cls || Prism::ModuleNode === cls) && Prism::StatementsNode === cls.body
    owner = cls.constant_path.slice.delete_prefix("::")
    next unless text.match?(/^(?:class|module) ::#{Regexp.escape(owner)}(?: |$)/)
    units << [owner,cls.body.body,text,rel,path]
  end
end
known = {}
emit = lambda do |unit,fn,kind,type,proof|
  owner,_,text,rel,path = unit
  key = [owner,kind,fn.name.to_s]
  prefix = kind == "singleton" ? "self." : ""
  lines = text.lines.grep(/^  def #{Regexp.escape(prefix+fn.name.to_s)}: .*-> untyped$/)
  next unless lines.one?
  old = lines.first.chomp
  next if text.include?(old+"\n ") && text.match?(/^#{Regexp.escape(old)}\n +\|/)
  fresh = old.sub(/untyped\z/,type)
  dst = File.join(out,rel)
  FileUtils.mkdir_p(File.dirname(dst))
  File.write(dst,(File.exist?(dst) ? File.read(dst) : text).sub(old,fresh))
  data["evidence"] << {key:,boot:data["boot"],before:old,after:fresh,
    origin:proof.merge(path:,line:fn.location.start_line,sig:Digest::SHA256.hexdigest(text),
    premises:"complete host dispatch, standard Rails query semantics, no external ivar initialization or dynamic writes")}
  p [key,type]
  known[key] = type
end
units.each do |unit|
  owner,nodes,sig = unit
  next unless sig.lines.any? { _1.include?("def self.find_by:") && _1.rstrip.end_with?("-> ::#{owner}?") }
  nodes.grep(Prism::SingletonClassNode).each do |sc|
    next unless Prism::SelfNode === sc.expression && Prism::StatementsNode === sc.body
    sc.body.body.grep(Prism::DefNode).each do |fn|
      chain = MemoScope.guarded_query(fn) or next
      emit.call(unit,fn,"singleton","(::#{owner} | nil)",{chain:,axiom:"relation-preserving query, normal find_by is model or nil"})
    end
  end
end
units.each do |unit|
  owner,nodes = unit
  defs = nodes.grep(Prism::DefNode).reject(&:receiver)
  types = {}
  defs.each do |fn|
    field,call = MemoScope.memo(fn,writes)
    next if field && ENV.fetch("HOLD_FIELDS","").split(",").include?(field.to_s)
    next unless Prism::CallNode === call && !call.safe_navigation? && call.arguments&.arguments&.one?
    root_call = call.receiver
    scope = Prism::CallNode === root_call ? root_call : nil
    model = scope ? scope.receiver : root_call
    next unless model && /\A[A-Z]\w*(?:::[A-Z]\w*)*\z/.match?(model.slice)
    model_unit = units.find { _1.first == model.slice } or next
    sig = model_unit[2]
    next if scope && (scope.arguments || scope.block || scope.safe_navigation? || !sig.lines.any? { _1.include?("def self.#{scope.name}:") && _1.rstrip.end_with?("-> ::#{model.slice}::ActiveRecord_Relation") })
    dep = [model.slice,"singleton",call.name.to_s]
    type = "(::#{model.slice} | nil)"
    next unless known[dep] == type || sig.lines.any? { _1.include?("def self.#{call.name}:") && _1.rstrip.end_with?("-> "+type) }
    next if scope && !sig.include?("forwards_to: ::#{model.slice}.#{call.name}")
    proof = {ivar:field,dispatch:dep,scope:scope&.name,contract:Digest::SHA256.hexdigest(sig)}
    proof[:dependency] = dep if known[dep]
    types[fn.name] = type if emit.call(unit,fn,"instance",type,proof)
  end
  defs.each do |fn|
    deps = MemoScope.select(fn,types) or next
    union = deps.map { types.fetch(_1).delete_prefix("(").delete_suffix(" | nil)") }.uniq.sort
    emit.call(unit,fn,"instance","(#{(union+["nil"]).join(" | ")})",{edges:deps.map { {dispatch:[owner,"instance",_1.to_s]} }})
  end
end
File.write(out+".json",JSON.generate(data))
