require "prism"
require "digest"
require "json"
require "rbs"
require "fileutils"

# Conditional source paths only. Each evidence row is independently retractable.
root,prefix,saved,dest,overlay = ARGV
facts = JSON.parse(File.read("#{saved}/full/facts.json"))
files = facts.dig("inputs","files")
models = facts["models"].to_h { [_1["name"],_1] }
rows = JSON.parse(File.read(prefix+".json"))
raise if File.exist?(dest)
FileUtils.cp_r(overlay || prefix+"-guarded",dest)
read = lambda do |path|
  s = File.binread("#{root}/#{path}")
  raise path unless Digest::SHA256.hexdigest(s) == files.fetch(path)
  s
end
def nodes(n,kind)
  found = []
  n.breadth_first_search { |x| found << x if kind === x; false }
  found
end
def chain(n)
  calls = []
  while Prism::CallNode === n && n.receiver
    raise if n.block || n.safe_navigation?
    calls.unshift(n)
    n = n.receiver
  end
  [n,calls]
end

evidence = []
rows.group_by { _1["owner"] }.each do |owner,defs|
  next unless defs.any? { _1["status"] == "unknown" && _1["match"] }
  c = facts["controllers"].find { _1["name"] == owner }
  next unless c && defs.map { _1["path"] }.uniq.one?
  path = defs.first["path"]
  tree = Prism.parse(read.call(path)).value
  klass = nodes(tree,Prism::ClassNode).find { "::"+_1.constant_path.slice == owner }
  next unless klass
  methods = klass.body.body.grep(Prism::DefNode).group_by(&:name)
  resolve = lambda do |name|
    ds = methods.fetch(name)
    raise unless ds.one? && !ds.first.receiver
    n = ds.first
    raise unless c["defined"][name.to_s] == {"path"=>path,"line"=>n.location.start_line}
    n
  end
  emit = lambda do |node,type,deps,iface=nil|
    r = defs.find { _1["byte"] == node.name_loc.start_offset }
    raise unless r && r["match"] && r["sha"] == files[path] && r["hosts"] == [owner]
    next unless r["old"] == "untyped"
    next if ENV["NO_AFTER"] && deps.key?(:paths)
    next if ENV["NO_AUTH"] && (deps.key?(:paths) || deps.key?(:origin))
    file = r["file"]
    target = "#{dest}/#{file}"
    src = File.read(File.exist?(target) ? target : "#{saved}/full/sig/sigfactory/#{file}")
    pattern = /^(  private def #{Regexp.escape(node.name.to_s)}: \(\) .* -> )untyped$/
    raise unless src.scan(pattern).one?
    src.sub!(pattern) { "#{$1}#{type}" }
    src << iface if iface
    RBS::Parser.parse_signature(src)
    FileUtils.mkdir_p(File.dirname(target))
    File.write(target,src)
    evidence << r.slice("path","sha","byte","owner","name","file").merge(type:,deps:)
  end
  klass.body.body.grep(Prism::CallNode).each do |cb|
    next unless cb.name == :after_action && !cb.receiver && !cb.block
    args = cb.arguments.arguments
    next unless args.size == 2 && Prism::SymbolNode === args.first && Prism::KeywordHashNode === args.last
    opt = args.last.elements
    next unless opt.one? && opt.first.key.slice == "only:" && Prism::ArrayNode === opt.first.value
    next unless methods.key?(args.first.unescaped.to_sym)
    final = resolve.call(args.first.unescaped.to_sym)
    next unless Prism::StatementsNode === final.body && final.body.body.one?
    iv,calls = chain(final.body.body.first)
    next unless Prism::InstanceVariableReadNode === iv && calls.map(&:name) == [:where,:touch_all]
    column = calls.last.arguments.arguments.fetch(0).unescaped
    raise unless calls.first.arguments.slice == "#{column}: nil"
    auth = c["callbacks"].select { !_1["conditional"] && !_1["only"] && _1["except"].empty? }.filter_map do |entry|
      loc = c["defined"][entry["method"]]
      next unless loc && files[loc["path"]]
      n = nodes(Prism.parse(read.call(loc["path"])).value,Prism::DefNode).find { _1.location.start_line == loc["line"] }
      next unless n
      nodes(n,Prism::LocalVariableWriteNode).filter_map do |w|
        expr = w.value
        next unless Prism::CallNode === expr && expr.name == :find_by && Prism::ConstantReadNode === expr.receiver
        nodes(n,Prism::InstanceVariableWriteNode).filter_map do |assign|
          next unless Prism::LocalVariableReadNode === assign.value && assign.value.name == w.name
          [assign.name,expr.receiver.slice,loc,files[loc["path"]],w.location.start_line,assign.location.start_line]
        end
      end
    end.flatten(2)
    paths = opt.first.value.elements.map do |a|
      raise unless c["actions"].include?(a.unescaped)
      action = resolve.call(a.unescaped.to_sym)
      writes = nodes(action,Prism::InstanceVariableWriteNode).select { _1.name == iv.name }
      raise unless writes.one? && action.body.body.include?(writes.first)
      start,tail = chain(writes.first.value)
      helper = nil
      if Prism::CallNode === start && !start.receiver && !start.arguments
        helper = resolve.call(start.name)
        start,head = chain(helper.body.body.last)
      else
        head,tail = tail,[]
      end
      raise unless Prism::InstanceVariableReadNode === start
      origins = auth.select { _1[0] == start.name }
      raise unless origins.one?
      model = models.fetch(origins.first[1])
      assoc,*steps = head
      info = model["associations"].find { _1["name"] == assoc.name.to_s }
      raise unless info && info["collection"] && !info["held"] && !info["scoped"] && info["extensions"].empty?
      result = models.fetch(info["model"])
      [model,result].each { read.call(_1.fetch("path")) }
      raise unless result["attributes"].any? { _1["name"] == column }
      scopes = tail.map(&:name) & result["scopes"].map(&:to_sym)
      raise unless (steps+tail).all? { |s| ([:order,:offset,:limit,:where,:preload,:merge].include?(s.name) && s.arguments) || (scopes.include?(s.name) && !s.arguments) }
      deps = {origin:origins.first,association:info,steps:steps.map(&:slice),models:[model,result].to_h { [_1["path"],files[_1["path"]]] }}
      {action:a.unescaped,write:writes.first.location.start_line,helper:helper&.name,deps:,tail:tail.map(&:name),scopes:}
    end
    raise if paths.empty?
    paths.group_by { _1[:helper] }.each do |name,group|
      next unless name
      raise unless group.map { _1[:deps] }.uniq.one?
      scopes = group.flat_map { _1[:scopes] }.uniq
      next unless scopes.one?
      deps = group.first[:deps]
      model = deps[:association]["model"]
      scope = scopes.first
      iface = "_#{model}#{scope.to_s.capitalize}"
      emit.call(resolve.call(name),"(::ActiveRecord::Relation & ::#{iface})",deps.merge(scope:),
        "\ninterface #{iface}\n  def #{scope}: () -> ::ActiveRecord::Relation\nend\n")
    end
    emit.call(final,"::Integer",{registration:cb.slice,paths:,column:,effect:"touch_all / update_all",excluded:["raised","halted"]})
  end
  methods.each_key do |name|
    n = methods[name].first
    next unless Prism::StatementsNode === n.body && n.body.body.one?
    write = n.body.body.first
    next unless Prism::InstanceVariableWriteNode === write && Prism::IfNode === write.value
    branch = write.value
    next unless branch.subsequent && Prism::ElseNode === branch.subsequent
    left,right = [branch,branch.subsequent].map { _1.statements&.body }.map { |body| body&.one? && body.first }
    next unless Prism::CallNode === left && left.name == :& && Prism::ConstantReadNode === right && left.receiver.slice == right.slice
    constants = klass.body.body.grep(Prism::ConstantWriteNode).select { _1.name == right.name }
    next unless constants.one?
    frozen = constants.first.value
    next unless Prism::CallNode === frozen && frozen.name == :freeze && Prism::ArrayNode === frozen.receiver
    next unless frozen.receiver.elements.all? { Prism::StringNode === _1 }
    emit.call(resolve.call(name),"::Array[::String]",{literal:frozen.slice,join:branch.slice,rule:"intersection selects from left"})
  end
end
p evidence.map { _1.values_at("owner","name",:type) }
File.write(dest+".json",JSON.pretty_generate({evidence:,rails:facts["rails"],facts:Digest::SHA256.file("#{saved}/full/facts.json").hexdigest,
  verified:false,assumptions:["registered ordinary controller entries only; no hidden writes, bypass, redefinition, prepend or early exit with another value",
    "listed aliases cover nonnil origins; nil raises on association send", "standard collection merge with same-model relations, scopes preserve model",
    "successful synchronous SQL update returns row count; no rollback guarantee", "literal constant stable and ordinary Array#&"]}))
