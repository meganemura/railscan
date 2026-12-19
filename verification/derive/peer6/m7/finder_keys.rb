require_relative "forward_catalog"
require "action_controller"
require "rack/mock"
app,out=ARGV
FileUtils.mkdir_p(out)
raise unless ActionPack.version.to_s=="8.1.4.1"
lines=pin("#{app}/config/routes.rb","da7be26acc34560cfaa7b6d25092b67731d0ab26be22e0be0616df076b9b441a").lines
# Only these pinned declarations. No application mount or app boot.
body=[*lines[110..123],*lines[130..142],lines[158],lines[263],*lines[286..289],"end\n"].join
rs=ActionDispatch::Routing::RouteSet.new
rs.draw { instance_eval(body) }
owners={
  "comments"=>"5fe2545fd3b8f3ab837f7f2b9c1a91348b1f992dffd014fdb8865fff567955dd",
  "stories"=>"cca0f6c90d102371da1d8fe839cfcdcd207cedfadd23ba1ed73d891de3947cbd",
  "suggestions"=>"8a02cbc6066718cd28cf45cfecd5724a5014be3b4835b74165d38ef47558af1d",
  "mod/stories"=>"d6c1b384d8c79e7d2f1e29d77f80d467a9117930576a6108a3d94a252a8cc4f5"}
actions=owners.to_h do |owner,sha|
  src=pin("#{app}/app/controllers/#{owner}_controller.rb",sha)
  t=Prism.parse(src)
  raise unless t.success?
  finder=owner=="comments" ? :find_comment : :find_story
  ns=[t.value]
  ns.each { |n| ns.concat(n.compact_child_nodes) }
  names=ns.grep(Prism::DefNode).filter_map do |d|
    d.name.to_s if d.body&.breadth_first_search { |x| Prism::CallNode===x && !x.receiver && x.name==finder }
  end
  if owner=="suggestions"
    raise unless src.include?("before_action :find_story!, only: [:new, :create]")
    names=%w[new create]
  elsif owner=="mod/stories"
    raise unless src.lines[3].strip=="before_action :find_story!"
    names=%w[edit update undelete destroy]
  end
  [owner,names]
end
rows=rs.routes.filter_map do |route|
  owner,action=route.defaults.values_at(:controller,:action)
  next unless actions.fetch(owner,[]).include?(action)
  keys=route.required_parts
  raise unless keys==[:id] || keys==[:story_id]
  [owner,action,route.verb,route.path.spec.to_s,keys.first.to_s]
end
p rows.group_by(&:first).transform_values { |xs| xs.map(&:last).tally }
raise unless rows.size==27 && rows.uniq.size==27
File.write("#{out}/routes.json",JSON.generate(rows))
def bind_params(row,query)
  owner,action,_,_,key=row
  req=ActionDispatch::Request.new(Rack::MockRequest.env_for("/?#{query}"))
  req.path_parameters={controller:owner,action:action,key.to_sym=>"7"}
  host=ActionController::Base.new
  host.request=req
  host.params
end
matrix=rows.product(["id[]=7","id[]="]).map do |row,query|
  params=bind_params(row,query)
  id=params[:id]
  raise unless row.last=="id" ? id=="7" : id==[query.end_with?("7") ? "7" : ""]
  params[:id]=["changed"]
  raise unless params[:id]==["changed"]
  [row,query,id]
end
p matrix.map { |x| x.last.class.name }.tally
File.write("#{out}/matrix.json",JSON.generate(matrix))
variants=[[],["other"],["unknown"],[{set:{value:"array"}}],["unknown",{set:{value:"scalar"}}]]
plans=rows.product(variants).map { |row,cs| {idKey:row.last=="id",changes:cs} }
path="#{out}/plans.json"
File.write(path,JSON.generate(plans))
log,status=Open3.capture2e("lean","--run","#{__dir__}/FinderKeys.lean",path)
puts log
raise log unless status.success?
answers=JSON.parse(log.lines.last).each_slice(variants.size).to_a
raise unless answers==rows.map { |r| x=r.last=="id"; [x,x,false,false,true] }
p answers.transpose.map { |col| col.count(true) }
