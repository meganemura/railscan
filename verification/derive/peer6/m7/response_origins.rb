require_relative "origin_index"
require_relative "check_branch_cover"
require "rbs"
def response_origins(app,projection,rows,rules,seeds,out)
  index=Hash.new{|h,k|h[k]=[]}
  pins=Dir.chdir(app){Dir["app/**/*.rb"].sort}.to_h do |path|
    raw=File.binread("#{app}/#{path}")
    tree=Prism.parse(raw.force_encoding("UTF-8"))
    raise path unless tree.success?
    OriginIndex.index(tree.value).each{|span,(*key,node)|index[key]<<[path,span,node]}
    [path,Digest::SHA256.hexdigest(raw)]
  end
  raise unless Digest::SHA256.hexdigest(pins.map{|p,h|p+"\0"+h}.join)=="1d79ebc432be7527252082cb9b4e1230e77299d15f31bb9fc908aed0cf932ed4"
  seeds[800000]=["Class#new","self is owner or subclass, ordinary allocation/initialize dispatch, stable class membership"]
  routes={}
  ids=[44,45,46,49,75,82,114,119,125,152,153,180,201,792,884,935,942]
  (ids+(654..678).step(2).to_a).each do |id|
    key=rows.fetch(id-2).fetch("key")
    raise id.inspect unless key.last=="return" && index[key.take(3)].one? && !rules.key?(id)
    path,span,node=index[key.take(3)].first
    *pre,last=node.body.body
    if ids.include?(id)
      raise unless pre.size==(id==49 ? 2 : 0) && pre.all?{|x|x.is_a?(Prism::InstanceVariableWriteNode)}
      pos=last.is_a?(Prism::IfNode)
      raise unless pos ? last.subsequent.nil? : last.is_a?(Prism::UnlessNode) && last.else_clause.nil?
      arms=last.statements.body
      call=arms.first
      name=[119,125].include?(id) ? :request_full_access : :head
      raise unless arms.one? && call.is_a?(Prism::CallNode) && !call.receiver && !call.block && call.name==name
      raise if name==:head && !(call.arguments.arguments.one? && call.arguments.arguments.first.is_a?(Prism::SymbolNode))
      deps=[name==:head ? 750001 : 122]
      tag=["ConditionalHead",pos,name,"ordinary dispatch; no escaping prefix, test or argument"]
      types=["true","nil"]
    else
      raise unless key.take(2)==["::Oauth::Error","true"] && pre.empty? && last.is_a?(Prism::CallNode) &&
        last.name==:new && !last.receiver && !last.block && last.arguments.arguments.size==2
      sym,alt=last.arguments.arguments
      raise unless sym.is_a?(Prism::SymbolNode) && alt.is_a?(Prism::OrNode) &&
        alt.left.is_a?(Prism::LocalVariableReadNode) && alt.right.is_a?(Prism::StringNode)
      types=[key.first]
      deps=[800000]
      tag=["FactoryReturn","implicit self; no input escape; def binding and defaults"]
    end
    raise unless rows[id-2]["type"]==types.join(" | ")
    routes[id]=types.map{|t|[t]}
    seeds[801000+id]=[path,pins[path],span,key,tag]
    rules[id]={head:id,needs:deps+[801000+id],current:true,type:types.join(" | "),stage:tag.first}
  end
  Dir.mkdir("#{out}/responses")
  check_branch_cover(rows,routes,"#{out}/responses",source:projection)
end
