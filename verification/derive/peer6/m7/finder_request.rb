require "action_controller"
require "rack/mock"
require_relative "finder_pair"
raise unless ActionPack.version.to_s=="8.1.4.1"
class RequestProbe < ActionController::Base
  def check(query,name)
    self.request=ActionDispatch::Request.new(Rack::MockRequest.env_for("/?#{query}"))
    @user=Actor.new
    first=@user
    v=send(name)
    v.nil? ? "nil" : v.class.name
  rescue NoMethodError => e
    raise unless Array===e.receiver && e.name==(name==:find_comment ? :story_id : :id)
    e.name.to_s
  rescue ActiveRecord::RecordNotFound
    "missing"
  ensure
    raise unless first.equal?(@user)
  end
end
app,_,out=ARGV
{"concerns/story_finder.rb"=>:find_story,"comments_controller.rb"=>:find_comment}.each do |path,name|
  tree=Prism.parse_file("#{app}/app/controllers/#{path}")
  node=tree.value.breadth_first_search { |n| Prism::DefNode===n && n.name==name }
  RequestProbe.class_eval(node.slice)
end
rows=[]
{find_story:"s",find_comment:"c"}.each do |name,short|
  ["id=1","id=#{short}","id[]=1","id[]=#{short}","id[]=1&id[]=1","id[]=9999","id=9999",""].each do |q|
    rows << [name,q,RequestProbe.new.check(q,name)]
  end
end
p rows
rows.each_slice(8).zip([["Story","id"],["Comment","story_id"]]).each do |rs,(model,field)|
  raise unless rs.map(&:last)==[model,model,field,model,field,"missing","missing","missing"]
end
File.write("#{out}/requests.json",JSON.generate(rows))
