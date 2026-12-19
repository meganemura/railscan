require_relative "selection"
require "fileutils"

# Model the successful continuation of calls on a possibly absent record.
# Do not use the receiver summary to type a standalone ivar read.
class Relations < Selection
  def initialize(models,bindings,classes,off)
    super(off:off)
    @models,@bindings,@classes = models,bindings,classes
  end

  def route(n)
    return @bindings[n.name] if Prism::InstanceVariableReadNode === n
    return unless Prism::CallNode === n && n.receiver && !n.block && !n.safe_navigation? && !@off.include?(n.name)
    if Prism::ConstantReadNode === n.receiver
      name = n.receiver.slice
      m = @models[name]
      return unless m && !m["class_method_owners"].key?(n.name.to_s)
      kind = case n.name
      when :all then :relation unless n.arguments
      when :find_by,:find_by! then :record if n.arguments
      end
      return [kind,name,["#{name}.#{n.name}"]] if kind
      return
    end
    kind,name,deps = route(n.receiver)
    return unless kind
    m = @models.fetch(name)
    if kind == :record && !n.arguments && !@off.include?(:association)
      a = m["associations"].find { _1["name"] == n.name.to_s }
      return unless a && a["collection"] && !a["held"] && !a["scoped"] && a["extensions"].empty? && @models[a["model"]]
      return [:proxy,a["model"],deps+["#{name}##{n.name}"]]
    end
    return unless [:proxy,:relation].include?(kind)
    if n.name == :find_by! && n.arguments
      return [:record,name,deps+["#{name}/find_by!"]]
    end
    return unless [:order,:includes].include?(n.name) && n.arguments
    owner = "::#{name}::ActiveRecord_"+(kind == :proxy ? "Associations_CollectionProxy" : "Relation")
    decl = @classes[owner]
    return unless decl && decl.members.any? { |x| RBS::AST::Members::MethodDefinition === x && x.kind == :instance &&
      x.name == n.name && x.overloads.all? { _1.method_type.type.return_type.to_s == "::#{name}::ActiveRecord_Relation" } }
    [:relation,name,deps+["#{owner}##{n.name}"]]
  end

  def visit(n)
    if Prism::InstanceVariableWriteNode === n
      kind,name,deps = route(n.value)
      @bindings[n.name] = kind == :record ? [kind,name,deps] : nil
    elsif Prism::CallNode === n
      kind,name,deps = route(n)
      if kind == :relation && @classes.key?("::#{name}::ActiveRecord_Relation")
        inspect_nested(n)
        return value(n,"::#{name}::ActiveRecord_Relation",deps)
      end
    end
    super
  end
end

root,out,saved = ARGV
facts = JSON.parse(File.read("#{saved}/full/facts.json"))
files = facts.dig("inputs","files")
models = facts["models"].select { |m| m["path"] && files[m["path"]] && Digest::SHA256.file("#{root}/#{m['path']}").hexdigest == files[m["path"]] }.to_h { [_1["name"],_1] }
folder = "#{saved}/full/sig/sigfactory"
classes = {}
Dir.glob("#{folder}/**/*.rbs").each do |path|
  src = File.read(path)
  next unless src.include?("::ActiveRecord_Relation <")
  RBS::Parser.parse_signature(src).last.grep(RBS::AST::Declarations::Class).each { classes[_1.name.to_s] = _1 }
end
prefix = "#{out}/#{File.basename(saved)}-full"
rows = JSON.parse(File.read(prefix+".json"))
added = rows.filter_map do |r|
  next unless r["status"] == "unknown" && !r["unsupported"]
  c = facts["controllers"].find { _1["name"] == r["owner"] }
  next unless c && c["actions"].include?(r["name"])
  src = File.binread("#{root}/#{r["path"]}")
  raise unless Digest::SHA256.hexdigest(src) == r["sha"]
  node = Prism.parse(src).value.breadth_first_search { Prism::DefNode === _1 && _1.name_loc.start_offset == r["byte"] }
  next unless Prism::StatementsNode === node.body && Prism::InstanceVariableWriteNode === node.body.body.last
  next unless node.body.body.all? { |x| Prism::InstanceVariableWriteNode === x || (Prism::IfNode === x && x.statements.body.one? && Prism::ReturnNode === x.statements.body.first && !x.subsequent) }
  seeds = {}
  c["callbacks"].each do |cb|
    next if cb["conditional"] || (cb["only"] && !cb["only"].include?(r["name"])) || cb["except"].include?(r["name"])
    loc = c["defined"][cb["method"]]
    next unless loc
    path = loc["path"]
    body = File.binread("#{root}/#{path}")
    raise unless Digest::SHA256.hexdigest(body) == files[path]
    ast = Prism.parse(body).value.breadth_first_search { Prism::DefNode === _1 && _1.location.start_line == loc["line"] }
    next unless ast
    locals = {}
    ast.breadth_first_search do |x|
      if Prism::LocalVariableWriteNode === x || Prism::InstanceVariableWriteNode === x
        bound = Relations.new(models,{},classes,[]).route(x.value)
        locals[x.name] = bound if bound && bound.first == :record
      end
      false
    end
    ast.breadth_first_search do |x|
      if Prism::InstanceVariableWriteNode === x
        b = Prism::LocalVariableReadNode === x.value ? locals[x.value.name] : locals[x.name]
        seeds[x.name] = [b[0],b[1],b[2]+[cb["method"],path,files[path]]] if b
      end
      false
    end
  end
  solve = ->(off) { Relations.new(models,off.include?(:callbacks) ? {} : seeds.dup,classes,off).result(node) }
  plan = solve.call([])
  next unless plan[:type] && plan[:type].include?("ActiveRecord_Relation")
  off = [:callbacks,:association,:all,:includes,:order,:find_by!,:redirect_to].select { !solve.call([_1])[:type] }
  r.slice("path","sha","byte","owner","name","file").merge(plan:,off:)
end
added.group_by { _1["file"] }.each do |file,group|
  existing = ["-gate",""].map { |suffix| "#{prefix}#{suffix}/#{file}" }.find { File.exist?(_1) }
  src = File.read(existing || "#{folder}/#{file}")
  group.each do |r|
    pat = /^(  def #{r['name']}: .* -> )untyped$/
    raise unless src.scan(pat).one?
    src.sub!(pat) { "#{$1}(#{r[:plan][:type]})" }
  end
  RBS::Parser.parse_signature(src)
  path = "#{prefix}-relations/#{file}"
  FileUtils.mkdir_p(File.dirname(path))
  File.write(path,src)
end
p added.map { [_1["owner"],_1["name"],_1[:plan][:type],_1[:off]] }
File.write(prefix+"-relations.json",JSON.pretty_generate({added:,accepted:false,
  assumptions:["indexed callback writes cover nonnil origins and only these", "no hidden mutations or alternate dispatch",
    "absent record fails on association access","standard ActiveRecord relation, all, find_by, includes, order and association contracts"]}))
