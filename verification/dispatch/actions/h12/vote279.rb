require "prism"
require "json"
require_relative "inputs238"
root=ARGV.fetch(0)
src,_,_,pins=Inputs238.read(root,"verify230")
held=ENV.fetch("HOLD","").split(",")
load File.join(__dir__,"cascade268.rb")
base=File.read("#{root}/merged.tsv")
proof=[]
names={"stories"=>"Story","comments"=>"Comment"}
names.each do |slug,model|
  path="app/controllers/#{slug}_controller.rb"
  source=src.fetch(path)
  entries=base.split("\0")
  record=entries.find{|r|r.lines.first.chomp==path}
  head,body=record.split("\n\n",2)
  abort unless source==body
  clazz=Prism.parse(source).value.statements.body.grep(Prism::ClassNode).first
  callback=clazz.body.body.find{|n|n.slice.start_with?("before_action :require_logged_in_user_or_400,")}
  clazz.body.body.grep(Prism::DefNode).select{|d|%i[upvote unvote flag].include?(d.name)}.each do |d|
    subject="@"+model.downcase
    raise unless callback.slice.include?(":"+d.name.to_s) && d.body.body.first.predicate.slice=="!(#{subject} = find_#{model.downcase}) || #{subject}.is_gone?"
    early=d.body.body.first
    raise unless Prism::ReturnNode===early.statements.body.first
    receiver=early.predicate.right.receiver
    path_scalar=slug=="comments" && !held.intersect?(%w[params_stable other_entries])
    before=path_scalar || !held.include?("effects")
    after=before || !held.intersect?(%w[standard_array_missing ordinary_missing])
    actor_deps=%w[authentication session_user callback_halt stable_actor]
    target_deps=%w[stable_subject ordinary_control stable_lookup]
    target_deps<<"reason_lookup" if d.name==:flag
    actor=!held.intersect?(actor_deps)
    target=after && !held.intersect?(target_deps)
    sites=[]
    d.body.breadth_first_search do |n|
      next false unless Prism::InstanceVariableReadNode===n && n.location.start_offset>=early.location.end_offset
      user=n.name==:@user
      next false unless user || n.name.to_s==subject
      offset=n.location.start_offset
      active=user ? actor : target
      tag=user ? "::User" : "::#{model}"
      line=[offset,n.name,tag].join("\t")
      head+="\n"+line if active && !head.lines.map(&:chomp).include?(line)
      sites<<{offset:,line:n.location.start_line,user:,active:,tag:}
      false
    end
    proof<<{path:,action:d.name,guard:receiver.location.start_offset,before:,after:,actor_deps:,target_deps:,actor:,target:,sites:}
  end
  base=(entries-[record]+[head+"\n\n"+body]).join("\0")
end
raise unless proof.size==6
rbs=File.read("tmp/pre279.rbs")
active=proof.select{|r|r[:action]==:flag}.all?{|r|r[:target]} && !held.intersect?(%w[closed_flag_entries forwarding_closed])
if active
  rbs.sub!("def can_flag?: (untyped obj)", "def can_flag?: (::Story | ::Comment obj)") or raise
end
File.write("#{root}/merged.tsv",base)
File.write("#{root}/sig/sigfactory/user.rbs",rbs)
File.write("#{root}/vote279-proof.json",JSON.pretty_generate({pins:,proof:,active:,held:}))
