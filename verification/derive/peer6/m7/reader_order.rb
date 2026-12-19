require_relative "reader_source"
require_relative "forward_catalog"
require "prism"
app,root,phase,out=ARGV
rows=JSON.parse(pin(phase,"f5b09ff5b7401c4778dfb89f8b0fefbb901436d2042e4b875942f79aa7664cb2"))
c=catalog(root)
plans=rows.reject{|r|r["phase"].end_with?("etter")}.group_by{|r|r["owner"]}.map do |owner,fields|
  src=reader_source(app,fields.first)
  ast=Prism.parse(src)
  raise unless ast.success?
  klass=ast.value.statements.body.grep(Prism::ClassNode).find{|x|"::"+x.constant_path.slice==owner}
  defs=klass.body.body.grep(Prism::DefNode)
  ct=defs.select{|x|x.name==:initialize}
  raise unless ct.one? && !ct.first.receiver
  init=ct.first
  mt=c.fetch(owner+"#initialize")[1].overloads
  raise unless mt.one?
  f=mt.first.method_type.type
  raise unless f.return_type.to_s=="void" && !f.rest_positionals && !f.rest_keywords && f.trailing_positionals.empty?
  p=init.parameters
  raise if p.rest || p.keyword_rest || p.block || !p.posts.empty?
  req=p.requireds.map(&:name)
  opt=p.optionals.map(&:name)
  raise unless req==f.required_positionals.map(&:name) && opt==f.optional_positionals.map(&:name)
  raise unless p.keywords.grep(Prism::RequiredKeywordParameterNode).map(&:name)==f.required_keywords.keys
  defaults=p.keywords.grep(Prism::OptionalKeywordParameterNode)
  raise unless defaults.map(&:name)==f.optional_keywords.keys && (defaults+p.optionals).all?{|x|Prism::NilNode===x.value}
  args=(f.required_positionals+f.optional_positionals).to_h{|x|[x.name,x]}.merge(f.required_keywords).merge(f.optional_keywords)
  ops=init.body.body.map do |x|
    if Prism::SuperNode===x && x.slice=="super(description || code.to_s)"
      next {name:"",rule:"super",input:"",omitted:false}
    end
    raise x.slice unless Prism::InstanceVariableWriteNode===x
    name=x.name.to_s.delete_prefix("@")
    row=fields.find{|r|r["name"]==name}
    raise unless row && x.value.slice==row["rhs"]
    rule=case x.value.slice
    when name then "direct"
    when "code.to_sym" then "symbol"
    when "Array(hosts).map { |host| normalize_host(host) }"
      raise unless defs.select{|z|z.name==:normalize_host}.map{|z|z.body.slice}==["host.to_s.downcase"]
      "map"
    when "(attributes || PERMITTED_ATTRIBUTES) & PERMITTED_ATTRIBUTES"
      const=klass.body.body.grep(Prism::ConstantWriteNode).select{|z|z.name==:PERMITTED_ATTRIBUTES}
      raise unless const.one? && const.first.value.name==:freeze &&
        const.first.value.receiver.elements.all?{|z|Prism::StringNode===z}
      "intersection"
    else raise x.slice
    end
    {name:,rule:,input:args.fetch(name.to_sym).type.to_s,omitted:(opt+f.optional_keywords.keys).include?(name.to_sym)}
  end
  raise unless ops.map{|x|x[:name]}.reject(&:empty?).sort==fields.map{|x|x["name"]}.sort
  {owner:,ops:,fields:fields.map{|r|r.slice("name","type","nullable")}}
end
File.write(out,JSON.generate(plans))
