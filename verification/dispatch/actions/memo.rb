require_relative "route_rules"
root,out = ARGV
rows = JSON.parse(File.read("#{out}/report.json"))["rows"]
old = JSON.parse(File.read("#{out}/impact.json"))["base"].to_h
old.merge!(JSON.parse(File.read("#{out}/routes.json"))["added"].to_h)
index = {}
writes = Hash.new { |h,k| h[k] = [] }
callbacks = []
memo_keys = []
files = {}
Dir.glob("#{root}/app/controllers/**/*.rb").sort.each do |path|
  src = File.binread(path)
  tree = Prism.parse(src)
  raise unless tree.success?
  file = path.delete_prefix(root+"/")
  sha = files[file] = Digest::SHA256.hexdigest(src)
  tree.value.breadth_first_search do |n|
    if n.type.to_s.start_with?("instance_variable_") && n.respond_to?(:name) && !n.is_a?(Prism::InstanceVariableReadNode)
      writes[n.name] << [file,n.location.start_offset]
      memo_keys << n.name if Prism::InstanceVariableOrWriteNode === n
    end
    false
  end
  tree.value.statements.body.grep(Prism::ClassNode).each do |c|
    next unless c.superclass && c.body
    name = "::#{c.constant_path.slice}"
    defs = c.body.body.grep(Prism::DefNode).reject(&:receiver)
    index[name] = index.key?(name) ? nil : {parent:"::#{c.superclass.slice}",id:"#{file}@#{sha}",defs:,file:}
    c.body.body.grep(Prism::CallNode).each do |n|
      next unless n.name == :before_action && !n.receiver && !n.block && n.arguments
      n.arguments.arguments.grep(Prism::SymbolNode).each do |sym|
        callbacks << [name,sym.unescaped.to_sym,n.location.start_offset]
      end
    end
  end
end

added = []
rejected = []
rows.each do |r|
  owner,m = r.values_at("owner","name")
  next if r["unsupported"] || old.key?([owner,m]) || !index[owner]
  analyzer = Routes.new(index,owner,[],{})
  _,node = analyzer.resolve(m.to_sym)
  next unless node && node.name_loc.start_offset == r["byte"] && Prism::StatementsNode === node.body && node.body.body.one?
  stmt = node.body.body.first
  next unless Prism::InstanceVariableOrWriteNode === stmt
  iv = stmt.name
  unless writes[iv] == [[r["path"],stmt.location.start_offset]]
    rejected << [owner,m,iv,writes[iv]]
    next
  end
  rhs = stmt.value
  if Prism::ArrayNode === rhs && rhs.elements.any? && rhs.elements.all? { Prism::StringNode === _1 }
    type = "::Array[::String]"
    deps = ["no element writes through aliases"]
  elsif (v = analyzer.permit(rhs))
    type = v.first.type
    deps = v.first.needs
  else
    next
  end
  sites = callbacks.select { |who,key,_| who == owner && key == node.name }
  dispatch = []
  unless sites.empty?
    index.each_key do |receiver|
      chain,target = Routes.new(index,receiver,[],{}).resolve(node.name)
      next unless target.equal?(node)
      dispatch << [receiver,chain]
    end
  end
  decl = "def #{m}: () ?{ (?) -> untyped } -> (#{type})"
  RBS::Parser.parse_signature("class #{owner}\n  #{decl}\nend")
  added << r.slice("path","sha","byte","owner","name").merge(ivar:iv,decl:,deps:,sites:,dispatch:,
    induction:["fresh receiver starts nil","successful RHS installs truthy value","raises do not install a value","same object reused on truthy read"])
end
p added.map { |x| [x["name"],x[:decl],x[:dispatch].size] }
conflicts = writes.select { |key,v| memo_keys.include?(key) && v.size > 1 }
p conflicts.keys
p rejected.map { _1.take(3) }
File.write("#{out}/memo.json",JSON.pretty_generate({added:,conflicts:,files:,rejected:,accepted:false,
  assumptions:["fresh requests","no hidden, inherited or external writes","no mutation of array elements",
   "standard Rails dispatch and Parameters","callback chains are potential targets only; filters and earlier halts may prevent execution"]}))
