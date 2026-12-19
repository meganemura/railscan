require_relative "forward_catalog"
app,out,keys=ARGV
routes=JSON.parse(pin("#{keys}/routes.json","486b55d76aac5de23ac12698899241eab4a1c7fdd0bddc226ebc4a3515dc19cb"))
proof=JSON.parse(pin("#{out}/readback.json","0bba97958925b9b742a6b4317a40bf284d9047b1d8a84d612c385967fe5ad75c"))
sites=JSON.parse(pin("#{out}/bodies.json","2e9929049eb3c1a4e11b7fc1ccecbf00bb6e57c8ffac12231ecfb75cb58d42d3")).last
auth=pin("#{app}/app/controllers/concerns/authenticatable.rb","31646e24fc3a68696741d4a344399d7658041f74fe6ae6bb5cd7add331e40917")
raise unless auth.include?("def require_logged_in_user_or_400")
class Vote
  COMMENT_REASONS=STORY_REASONS={"S"=>"Spam"}.freeze
  def self.on(**args)
    Thread.current[:captured]=args
    nil
  end
end
class HiddenStory
  def self.hide_story_for_user(*) = nil
end
class Record
  attr_accessor :change
  def is_gone?
    change&.call
    false
  end
  def subhead? = false
end
class Actor
  def can_flag?(*) = true
end
class Controller
  def render(**) = "body"
  def request = self
  def xhr? = true
  def params
    @n+=1
    {reason:@n==2 && @mutate ? ["S"] : "S"}
  end
  def find_comment = @found
  def find_story = @found
  def trial(name,found,mutate=false)
    @found,@user,@mutate,@n=found,Actor.new,mutate,0
    Thread.current[:captured]=nil
    send(name)
    Thread.current[:captured]
  end
end
plans=[]
index=[]
sites.each do |path,hash,line,lo,hi,args|
  next unless path.start_with?("app/controllers/")
  src=pin("#{app}/#{path}",hash)
  tree=Prism.parse(src)
  raise unless tree.success?
  ns=[tree.value]
  ns.each { |x| ns.concat(x.compact_child_nodes) }
  d=ns.grep(Prism::DefNode).find { |n| n.location.start_offset<=lo && hi<=n.location.end_offset }
  raise unless [:upvote,:unvote,:flag].include?(d.name)
  auth_hook=ns.grep(Prism::CallNode).find { |n| n.name==:before_action && n.slice.include?(":require_logged_in_user_or_400") }
  raise unless auth_hook.slice.include?(":#{d.name}")
  controller=File.basename(path,"_controller.rb")
  comment=controller=="comments"
  attr=comment ? :comment : :story
  raise unless d.body.body.first.predicate.slice=="!(@#{attr} = find_#{attr}) || @#{attr}.is_gone?"
  raise unless args.fetch(attr.to_s)=="@#{attr}" && args.fetch("user")=="@user"
  matched=routes.select { |o,a,*| o==controller && a==d.name.to_s }
  raise unless matched.one?
  route=matched.first
  host=Class.new(Controller)
  host.class_eval(d.slice)
  raise if host.new.trial(d.name,nil)
  begin
    host.new.trial(d.name,[])
    raise
  rescue NoMethodError => e
    raise unless e.name==:is_gone? && Array===e.receiver
  end
  ok=host.new.trial(d.name,Record.new)
  raise unless Record===ok[attr] && Actor===ok[:user]
  if d.name==:flag
    raise unless ok[:reason]=="S" && host.new.trial(d.name,Record.new,true)[:reason]==["S"]
  end
  target=Record.new
  receiver=host.new
  target.change=-> { receiver.instance_variable_set(:@user,nil) }
  if d.name==:flag
    begin
      receiver.trial(d.name,target)
      raise
    rescue NoMethodError => e
      raise unless e.name==:can_flag? && e.receiver.nil?
    end
  else
    raise unless receiver.trial(d.name,target)[:user].nil?
  end
  index << [path,line,d.name,route]
  base={isComment:comment,idScalar:route.last=="id",kept:false,blocked:false,goneMissing:true,
        targetStable:true,userAtRead:true,reasonAtRead:true}
  plans.concat([base,base.merge(goneMissing:false),base.merge(goneMissing:false,kept:true,blocked:true),
                base.merge(userAtRead:false),base.merge(targetStable:false),base.merge(reasonAtRead:false)])
end
raise unless index.size==6
file="#{out}/sites.json"
File.write(file,JSON.generate([proof.first,plans]))
log,status=Open3.capture2e("lean","--run","#{__dir__}/VoteSite.lean",file)
raise log unless status.success?
answers=JSON.parse(log.lines.last).each_slice(6).to_a
p answers.transpose.map { |xs| xs.compact.size }
raise unless answers.transpose.map { |xs| xs.compact.size }==[6,3,6,0,0,0]
File.write("#{out}/site-results.json",JSON.generate(index.zip(answers)))
cases=[]
index.each_with_index do |(_,_,name,_),i|
  site=plans.fetch(i*6)
  base={flag:name==:flag,callbackAuth:true,throughFinder:true,canFlagRequiresUser:true,
        untilUserArg:true,keyTest:true,reasonPreserved:true}
  [base,base.merge(throughFinder:false),base.merge(untilUserArg:false),
   base.merge(reasonPreserved:false),base.merge(throughFinder:false,canFlagRequiresUser:false)].each do |p|
    cases << [site,p]
  end
end
path="#{out}/stages.json"
File.write(path,JSON.generate([proof.first,cases]))
log,status=Open3.capture2e("lean","--run","#{__dir__}/VoteStages.lean",path)
raise log unless status.success?
results=JSON.parse(log.lines.last).each_slice(5).to_a
summary=results.transpose.map { |rs| [rs.count(&:first),rs.map(&:last).compact.size] }
p summary
raise unless summary==[[3,6],[3,2],[3,0],[3,4],[3,0]]
File.write("#{out}/stage-results.json",JSON.generate(index.zip(results)))
