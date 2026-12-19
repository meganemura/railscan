require "action_controller"
require "action_dispatch"
require "digest"
require "json"
file,manifest,out=ARGV
sha=Digest::SHA256.file(file).hexdigest
raise unless sha=="da7be26acc34560cfaa7b6d25092b67731d0ab26be22e0be0616df076b9b441a"
source=File.read(file).lines[1...-1].reject{|l|l.include?("mount MissionControl")}.join
source.gsub!("Rails.application.config.force_ssl","false")
source.gsub!(/(?:Category|Utils|Tag|IntervalHelper|UsernameAttribute)::[A-Z_]+/,'/[a-z0-9]+/')
router=ActionDispatch::Routing::RouteSet.new
router.draw{instance_eval(source,file,2)}
routes=router.routes.map do |r|
  [r.defaults[:controller],r.defaults[:action],r.path.spec.to_s,r.required_parts.map(&:to_s)]
end
data=JSON.parse(File.read(manifest))
rows=data["rows"].select{|r|r[4]}.map do |path,scope,pos,expr,*|
  owner=path.delete_prefix("app/controllers/").delete_suffix("_controller.rb")
  key=expr[/\Aparams\[:(\w+)\]\z/,1]
  entries=routes.select{|c,a,*|c==owner && a==scope&.first}
  status=if !key then :dynamic
  elsif entries.empty? then :indirect
  elsif entries.all?{|r|r.last.include?(key)} then :required
  elsif entries.any?{|r|r.last.include?(key)} then :mixed
  else :optional end
  {path:,scope:,pos:,key:,entries:,status:}
end
p [routes.size,rows.map{|r|r[:status]}.tally]
p rows.group_by{|r|r[:key]}.select{|k,v|v.all?{|r|r[:status]==:required}}.keys
File.write(out,JSON.pretty_generate({sha:,pins:data["pins"],routes:,rows:,verified:false}))
