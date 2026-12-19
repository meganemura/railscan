require_relative "reader_inventory"
app,inventory,prior,out=ARGV
raise unless Bridge133.sha(inventory)=="e0b7b4a30828285fe1e9d426348e2ffc129ea44497ef2b2538fb00a57b2f8aa4"
defs=ReaderInventory.sources(app)
if prior!="-"
  raise unless Bridge133.sha(prior)=="05769bf5cf810a38b226e14db3a5be490ed8f3c99f1a69f5c4ce630a3abf4863"
  a=JSON.load_file(prior)
  raise unless defs.flat_map{|x|x[:slots].map{|s|s[:id]}}==a.map(&:first)
end
def walk(n,owner,&blk)
  if Prism::ClassNode===n || Prism::ModuleNode===n
    owner=owner+"::"+n.constant_path.slice
  end
  yield n,owner
  n.compact_child_nodes.each{|x|walk(x,owner,&blk)}
end
fields=[]
JSON.load_file(inventory).each do |path,sha,sites|
  file="#{app}/#{path}"
  raise unless Bridge133.sha(file)==sha
  got=[]
  walk(Prism.parse_file(file).value,"") do |x,o|
    next unless Prism::CallNode===x && %i[attr_accessor attr_reader].include?(x.name)
    raise if x.receiver || x.block
    x.arguments.arguments.each do |arg|
      n=arg.unescaped
      got<<[x.location.start_line,n,x.name.to_s]
      fields<<{owner:o,name:n,macro:x.name.to_s,path:,sha:}
    end
  end
  raise unless got.sort==sites
end
raise unless fields.size==33 && fields.uniq{|x|x.values_at(:owner,:name)}.size==33
def rule(n,d,rows)
  case n
  when Prism::LocalVariableReadNode
    i=d[:signature].index{|kind,name|%w[req opt].include?(kind) && name==n.name.to_s}
    return ["arg",d[:slots][i][:index]] if i
  when Prism::CallNode
    if n.slice=="IntervalHelper.interval_start(length)"
      target=rows.find{|r|r[:key]==["::IntervalHelper","singleton","interval_start"]}
      return ["call",target[:slots].last[:index]]
    end
    return ["integer",nil] if n.slice=="params[:page].to_i"
  when Prism::IfNode
    if n.statements.body.size==1 && n.subsequent.is_a?(Prism::ElseNode) &&
        n.subsequent.statements.body.size==1 && Prism::SymbolNode===n.subsequent.statements.body.first &&
        %w[params[:order].to_sym params[:what].to_sym].include?(n.statements.body.first.slice)
      return ["symbol",nil]
    end
  when Prism::IntegerNode then return ["integer",nil]
  when Prism::NilNode then return ["nil",nil]
  end
  ["unknown",nil]
end
fields.each do |f|
  name=f[:name]
  ds=defs.select{|d|d[:key].first==f[:owner] && d[:key][1]=="instance"}
  raise if ds.any?{|d|d[:key].last==name}
  writes=[]
  ds.each do |d|
    body=d[:node].body
    next unless body
    walk(body,f[:owner]) do |n,_|
      next unless Prism::InstanceVariableWriteNode===n && n.name.to_s=="@"+name
      kind,i=rule(n.value,d,defs)
      init=d[:key].last=="initialize" && body.body.include?(n)
      writes<<{kind:,index:i,init:,line:n.location.start_line,rhs:n.value.slice,method:d[:key].last}
    end
  end
  f[:writes]=writes
end
p fields.reject{|f|f[:macro]=="attr_accessor"}.map{|f|[f[:name],f[:writes].map{|w|w.values_at(:kind,:index,:init)}]}
File.write("#{out}/fields.json",JSON.generate(fields))
File.write("#{out}/slots.json",JSON.generate(a.map(&:last))) if a
