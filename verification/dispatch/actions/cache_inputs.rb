require_relative "forward_exit"

def interval(root,facts,fn,var)
  bind=all(fn,Prism::LocalVariableWriteNode).select { _1.name==var.name }
  return unless bind.one? && bind.first.value.name==:time_interval
  guard=fn.body.body.find { |x| Prism::IfNode===x && x.predicate.slice=="#{var.name}[:placeholder]" }
  return unless guard && guard.location.end_offset<var.location.start_offset && Prism::ReturnNode===guard.statements.body.last
  path="app/helpers/interval_helper.rb"
  src=File.binread("#{root}/#{path}")
  sha=Digest::SHA256.hexdigest(src)
  raise unless sha==facts.dig("inputs","files",path)
  tree=Prism.parse(src).value
  helper=all(tree,Prism::DefNode).find { _1.name==:time_interval }
  branch=helper.body.body.last
  return unless branch.subsequent.statements.slice=="PLACEHOLDER" && all(helper,Prism::ReturnNode).all? { _1.slice=="return PLACEHOLDER" }
  value=branch.statements.body.last
  return unless Prism::HashNode===value && value.elements.map { _1.key.unescaped }==%w[param dur intv human placeholder] &&
    value.elements.last.value.slice=="false" && src.include?("placeholder: true")
  ["::Hash[::Symbol, ::String | ::Integer | bool]",{path:,sha:,guard:guard.slice,record:value.slice}]
end

def field(node,fn,root,facts,row)
  case node
  when Prism::TrueNode then ["bool","literal"]
  when Prism::InstanceVariableReadNode
    return unless node.name==:@user && row["origins"].any? { _1["host"]=="User" && _1["source"].include?("@user.") }
    ["::User?","authentication before callback or nil"]
  when Prism::LocalVariableReadNode then interval(root,facts,fn,node)
  when Prism::CallNode
    if node.name==:join
      sort=node.receiver
      return unless Prism::CallNode===sort && sort.name==:sort && !sort.block && !sort.arguments &&
        Prism::LocalVariableReadNode===sort.receiver
      writes=all(fn,Prism::LocalVariableWriteNode).select { _1.name==sort.receiver.name }
      return unless writes.one? && writes.first.location.end_offset<node.location.start_offset
      split=writes.first.value
      return unless Prism::CallNode===split && split.name==:split && !split.block && !split.safe_navigation? &&
        split.receiver&.slice&.match?(/\Aparams\[:\w+\]\z/) && split.arguments&.slice=='","'
      return ["::String",{origin:writes.first.slice,chain:"String#split -> Array#sort -> Array#join"}]
    end
    return unless Prism::InstanceVariableReadNode===node.receiver && !node.arguments
    writes=all(fn,Prism::InstanceVariableWriteNode).select { _1.name==node.receiver.name }
    return unless writes.one? && writes.first.location.end_offset<node.location.start_offset && writes.first.value.name==:find_by!
    model=facts["models"].find { _1["name"]==writes.first.value.receiver.slice }
    attr=model["attributes"].find { _1["name"]==node.name.to_s }
    return unless attr && attr["reads"]=="::String"
    ["::String?",{seed:writes.first.slice,attribute:attr}]
  end
end

root,saved,page,prior,dest=ARGV
raise if File.exist?(dest)
facts=JSON.parse(File.read("#{saved}/full/facts.json"))
ledger=JSON.parse(File.read(page))
raise unless ledger["boot"]==Digest::SHA256.file("#{saved}/full/facts.json").hexdigest
FileUtils.cp_r(prior,dest)
off=ENV.fetch("REVOKE","").split(",")
rows=ledger["ledger"].map do |row|
  src=File.binread("#{root}/#{row["path"]}")
  raise unless row["sha"]==Digest::SHA256.hexdigest(src) && row["sha"]==facts.dig("inputs","files",row["path"])
  row["hashes"].each { |path,sha| raise unless Digest::SHA256.file("#{root}/#{path}").hexdigest==sha }
  tree=Prism.parse(src).value
  defs=all(tree,Prism::DefNode)
  calls=all(tree,Prism::CallNode)
  wrapper=defs.find { _1.name_loc.start_offset==row["wrapper_byte"] }
  raise unless wrapper.parameters.optionals.one? && wrapper.parameters.optionals.first.value.slice=="{}"
  sites=calls.select { _1.name==wrapper.name }
  raise unless sites.size==row["entries"].size
  fields=sites.map do |site|
    fn=defs.find { all(_1,Prism::CallNode).include?(site) }
    raise unless row["entries"].include?([site.location.start_line,site.arguments.slice,site.block.body.body.first.location.start_line])
    hash=site.arguments.arguments.first
    raise unless Prism::KeywordHashNode===hash && site.arguments.arguments.one?
    values=hash.elements.map do |pair|
      raise unless Prism::AssocNode===pair && Prism::SymbolNode===pair.key
      t,dep=field(pair.value,fn,root,facts,row)
      raise pair.slice unless t
      {key:pair.key.unescaped,expr:pair.value.slice,type:t,dep:}
    end
    {line:site.location.start_line,byte:site.message_loc.start_offset,entry:fn.name,values:}
  end
  types=fields.flat_map { _1[:values].map { |v| v[:type] } }.uniq
  types.delete("::String") if types.include?("::String?")
  type="::Hash[::Symbol, #{types.join(' | ')}]"
  path="#{dest}/"+row["path"].delete_prefix("app/controllers/").sub(/\.rb$/,".rbs")
  text=File.read(path)
  models=row["origins"].map { _1["model"] }.uniq
  raise unless models.one?
  relation="::#{models.first}::ActiveRecord_Relation"
  auth=types.include?("::User?") && off.include?("auth")
  scope_changed=false
  if !auth && !off.include?("scope")
    scope_changed=!!text.sub!(/^(  private def #{row["name"]}: \()untyped scope/) { "#{$1}#{relation} scope" }
  end
  cache_changed=false
  unless auth || off.include?("opts") || (off.include?("interval") && types.any? { _1.start_with?("::Hash") })
    cache_changed=!!text.sub!(/^(  private def #{wrapper.name}: \(\?)untyped opts/) { "#{$1}#{type} opts" }
  end
  RBS::Parser.parse_signature(text)
  File.write(path,text)
  {owner:row["owner"],type:,relation:,scope_changed:,cache_changed:,fields:,origins:row["origins"]}
end
p rows.map { _1.values_at(:owner,:type,:scope_changed,:cache_changed) }
File.write(dest+".json",JSON.pretty_generate({rows:,verified:false,boot:ledger["boot"],page:Digest::SHA256.file(page).hexdigest,
  assumptions:ledger["assumptions"]+["all indexed keyword hashes have symbol keys; stable model readers, String route captures, auth and interval helper",
    "scope returns modeled by generated relations; no claim that cache keys are unique"]}))
