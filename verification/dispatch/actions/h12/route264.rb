require "action_controller"
require "action_dispatch"
require "rack/mock"
require "json"
require "digest"

base="tmp/ix136"
root=ARGV.fetch(0)
data=JSON.parse(File.read("#{root}/route262.json"))
file="#{base}/config/routes.rb"
raise unless Digest::SHA256.file(file).hexdigest==data.fetch("routes_sha")
constraints={
  "Category"=>["app/models/category.rb","CATEGORY_FORMAT"],
  "Tag"=>["app/models/tag.rb","TAG_FORMAT"],
  "UsernameAttribute"=>["app/models/concerns/username_attribute.rb","VALID_USERNAME"],
  "Utils"=>["extras/utils.rb","RANDOM_STR_FORMAT"]
}
pins={}
constraints.each do |owner,(path,name)|
  path=File.join(base,path)
  pins[path]=Digest::SHA256.file(path).hexdigest
  lines=File.readlines(path).grep(/^  #{name} = \//)
  raise unless lines.one?
  Object.const_set(owner,Module.new).module_eval(lines.first,path)
end
interval="#{base}/app/helpers/interval_helper.rb"
pins[interval]=Digest::SHA256.file(interval).hexdigest
eval(File.readlines(interval).first(8).join+"end\n",TOPLEVEL_BINDING,interval)
source=File.readlines(file)[1...-1].reject{|l|l.include?("mount MissionControl")}.join
source.gsub!("Rails.application.config.force_ssl","false")
router=ActionDispatch::Routing::RouteSet.new
router.draw{instance_eval(source,file,2)}
class Capture264 < ActionController::Base
  def capture
    render plain: JSON.generate([controller_path,action_name,params[:id],params[:story_id]])
  end
end
module Mod; end
class StoriesController < Capture264; end
class SuggestionsController < Capture264; end
class CommentsController < Capture264; end
class Mod::StoriesController < Capture264; end
rows=data.fetch("rows")
rows.each do |row|
  clazz=row.fetch("host").constantize
  clazz.alias_method(row.fetch("action"),:capture)
end
routes=router.routes.to_a
out=rows.map do |row|
  slug,action,path,keys=row.fetch("route")
  li=routes.index{|r|[r.defaults[:controller],r.defaults[:action],r.path.spec.to_s,r.required_parts.map(&:to_s)]==row["route"]}
  raise row.inspect unless li
  route=routes.delete_at(li)
  url=path.delete_suffix("(.:format)").gsub(/:(?:story_)?id/,"abc123")
  verb=route.verb
  actual=["id[]=7","id[]="].map do |query|
    env=Rack::MockRequest.env_for("#{url}?#{query}",method:verb)
    code,_,body=router.call(env)
    text=+""
    body.each{|s|text<<s}
    body.close if body.respond_to?(:close)
    raise [code,url,text[0,150]].inspect unless code==200
    resolved=JSON.parse(text)
    raise [row,resolved].inspect unless resolved.take(2)==[slug,action]
    raise resolved.inspect unless row["scalar"] ? resolved[2]=="abc123" : resolved[2].is_a?(Array) && resolved[3]=="abc123"
    resolved
  end
  {label:row["label"],url:,verb:,actual:}
end
p [out.size,out.flat_map{|r|r[:actual]}.map{|r|r[2].class.name}.tally]
File.write("#{root}/route264.json",JSON.pretty_generate({pins:,routes:data["routes_sha"],out:}))
Router264=router
