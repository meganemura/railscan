require_relative "forward_catalog"
require "prism"
boot,plan,source,inventory,ledger,out = ARGV
ts = JSON.parse(pin(boot,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))["templates"]
hosts = JSON.parse(pin(plan,"a94a0137b9f8c9b3e61008ac63e5de8982f02a21e9053be9a04a6e2227d3a6f1"))["hosts"]
f = JSON.parse(pin(source,"d0902207b95811fc6487bf480772950ccc0e0497e34d794baebfdbb2faa65685"))
pin(inventory,"480c157ab6a65a830b2c481b6ca7207baedef1bb595b7d68d6be7872a2b20a48")
token = JSON.parse(pin(ledger,"b831ff4031ef0db369d221b00673c398f9aa9ad4439e1bd6fd2526f0858cef3b")).find{|r|r["line"]==83}
raise unless token["key"]==["::ApiToken","false","raw_token","return"] && token["decoded"]=="::String?"
states = JSON.parse(pin(ARGV.fetch(6),"53c6b9b5c63f3b6e1802f8df26b57a8cb3036b87cea519c90b8b2f79ae3ddccb"))
names = f["origins"].map{|o|o["name"]}
raise unless names.uniq.size==34
def tags(t)
  case t
  when RBS::Types::Optional then tags(t.type)+["nil"]
  when RBS::Types::Union then t.types.flat_map{|x|tags(x)}
  else t.to_s=="untyped" ? [] : [t.to_s]
  end
end
def infer(n,writes,paths)
  case n
  when Prism::StringNode then ["literal",["::String"]]
  when Prism::SymbolNode then ["literal",[n.slice]]
  when Prism::TrueNode,Prism::FalseNode then ["literal",["bool"]]
  when Prism::InstanceVariableReadNode
    field = n.name.to_s.delete_prefix("@")
    if %w[book leaf].include?(field) && paths.any? && paths.all?{|x|x["state"].fetch(field)}
      return ["callback."+field,["::"+field.capitalize]]
    end
  when Prism::ConstantReadNode
    return ["constant",["singleton(::#{n.name})"]] if %i[Page Picture Section].include?(n.name)
  when Prism::LocalVariableReadNode
    xs = writes.fetch(n.name,[])
    if xs.one? && xs.first.location.end_offset<n.location.start_offset
      v = xs.first.value
      if Prism::CallNode===v && !v.receiver && %i[book_slug_url join_url session_transfer_url].include?(v.name)
        return ["route.#{v.name}",["::String"]]
      end
    end
  end || (n.slice=="@api_token.raw_token" ? ["ledger.83",%w[::String nil]] : ["unknown",[]])
end
require_relative "partial_local"
Dir.mkdir(out)
bindings = partial_local(ts,states,out)
sites = []
samples = []
ts.each do |t|
  next unless t["code"]
  tree = Prism.parse("def render_template\n"+t["code"]+"\nend")
  raise unless tree.success?
  ns = [tree.value]
  ns.each{|n|ns.concat(n.compact_child_nodes)}
  writes = ns.grep(Prism::LocalVariableWriteNode).group_by(&:name)
  ns.grep(Prism::CallNode).each do |c|
    next if c.receiver && !(Prism::SelfNode===c.receiver)
    next unless (mid = names.index(c.name.to_s))
    paths = states.fetch(t["path"],[])
    owners = t["owners"] | paths.map{|p|p["target"].split("#").first}
    locals = bindings.select{|(path,_),_|path==t["path"]}
    owners |= locals.values.flatten.map{|target|target.split("#").first}
    ids = owners.map{|h|hosts.index(h) or raise}
    idx = f["rows"].index{|r|q=r["proj"]["query"];q && q["methodId"]==mid && (ids-q["hosts"]).empty?}
    sig = f["decoded"].fetch(idx)["branches"].fetch(0)
    m = RBS::Parser.parse_method_type(sig)
    a = m.type
    raise unless m.block && !m.block.required && a.optional_positionals.empty? &&
      a.trailing_positionals.empty? && !a.rest_positionals && (!c.block || Prism::BlockNode===c.block)
    formal = {}
    a.required_positionals.each_with_index{|p,i|formal[i.to_s]=tags(p.type)}
    a.required_keywords.each{|k,p|formal[k.to_s]=tags(p.type)}
    required = formal.keys
    a.optional_keywords.each{|k,p|formal[k.to_s]=tags(p.type)}
    actual = []
    Array(c.arguments&.arguments).each_with_index do |n,i|
      if Prism::KeywordHashNode===n
        n.elements.each do |kv|
          raise unless Prism::AssocNode===kv && Prism::SymbolNode===kv.key
          key = kv.key.unescaped
          formal[key] ||= tags(a.rest_keywords.type) if a.rest_keywords
          actual << [key,kv.value]
        end
      else
        actual << [i.to_s,n]
      end
    end
    origins = actual.map do |k,n|
      if Prism::CallNode===n && !n.receiver && !n.arguments && !n.block && locals.key?([t["path"],n.slice])
        [k,n.slice,"partial."+n.slice,["::"+n.slice.capitalize]]
      else
        [k,n.slice,*infer(n,writes,paths)]
      end
    end
    sites << [t["path"],c.location.start_line-1,c.name,!!c.block,origins]
    samples << {idx:,hosts:ids,methodId:mid,required:,signature:sig,formal:formal.map{|key,v|{key:,tags:v}},
      actual:origins.map{|key,_,_,v|{key:,tags:v}}}
  end
end
raise unless sites.size==88
file = "#{out}/samples.json"
variants = [%w[literal],%w[literal constant],%w[literal constant route.book_slug_url route.join_url route.session_transfer_url ledger.83],%w[literal constant route.book_slug_url route.join_url route.session_transfer_url ledger.83 callback.book callback.leaf],nil].flat_map do |policy|
  samples.zip(sites).map do |c,s|
    c.merge(actual:c[:actual].zip(s.last).map{|arg,src|!policy || policy.include?(src[2]) ? arg : arg.merge(tags:[])})
  end
end
File.write(file,JSON.generate(variants))
log,ok = Open3.capture2e("lean","--run","#{__dir__}/TemplateArgs.lean",source,inventory,file)
raise log[0,300] unless ok.success?
flags = JSON.parse(log.lines.last).each_slice(88).to_a
p flags.map{|xs|xs.count(true)}
p sites.zip(flags.last).reject(&:last).map{|s,_|s[2]}.tally
File.write("#{out}/ledger.json",JSON.generate([sites,flags]))
raise unless flags.map{|xs|xs.count(true)}==[41,41,51,58,66]
controls = samples.zip(flags.last).select(&:last).map(&:first).flat_map do |c|
  bad = [c.merge(hosts:[]),c.merge(methodId:999),c.merge(signature:"invalid"),
    c.merge(actual:c[:actual]+[{key:"not_a_parameter",tags:["bool"]}])]
  bad << c.merge(actual:[]) if c[:required].any?
  if c[:actual].any?
    bad << c.merge(actual:c[:actual]+[c[:actual].first])
    bad << c.merge(actual:c[:actual].map{|a|a.merge(tags:a[:tags]+["other"])})
  end
  bad
end
negative = "#{out}/negative.json"
File.write(negative,JSON.generate(controls))
log,ok = Open3.capture2e("lean","--run","#{__dir__}/TemplateArgs.lean",source,inventory,negative)
raise log[0,300] unless ok.success? && JSON.parse(log.lines.last)==[false]*controls.size
p controls.size
