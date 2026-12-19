require_relative "finder_request"
out=ARGV.fetch(2)
routes=JSON.parse(File.read("#{out}/routes.json"))
Story.create!(id:7,short_id:"abc7")
Comment.create!(id:7,short_id:"xyz7",story_id:7)
class KeyProbe < RequestProbe
  def check_key(route,drop,change)
    owner,action,_,_,key=route
    name=owner=="comments" ? :find_comment : :find_story
    req=ActionDispatch::Request.new(Rack::MockRequest.env_for("/?id[]=7"))
    req.path_parameters={controller:owner,action:action,key.to_sym=>"7"}
    self.request=req
    host=self
    @user=Actor.new
    @user.define_singleton_method(:is_admin?) do
      host.params[:id]=["7"] if change
      host.instance_variable_set(:@user,nil) if drop
      true
    end
    value=send(name)
    raise unless Array===value ? value.map(&:id)==[7] : value.id==7
    value.class.name
  rescue NoMethodError => e
    raise unless Array===e.receiver && e.name==(name==:find_comment ? :story_id : :id)
    "blocked"
  end
end
replay=routes.product([false,true],[false,true]).map do |route,drop,change|
  label=KeyProbe.new.check_key(route,drop,change)
  expected=if !change && route.last=="id"
             route.first=="comments" ? "Comment" : "Story"
           else
             drop ? "Array" : "blocked"
           end
  raise unless label==expected
  [route,drop,change,label]
end
p replay.group_by { |_,d,c,_| [d,c] }.transform_values { |rs| rs.map(&:last).tally }
File.write("#{out}/replay.json",JSON.generate(replay))
