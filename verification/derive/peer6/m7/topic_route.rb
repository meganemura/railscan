require_relative "topic_take"
app,_,out=ARGV
src=pin("#{app}/app/models/topic.rb","2c664eb979c4504c41715916a5f59197799bea4d43180c5dd4e4090bd8055a79")
defs=collect_nodes(src).grep(Prism::DefNode)
merge,detach=[:merge!,:unmerge!].map do |name|
  method=defs.find { |d| d.name==name }
  tx=method.body.body.fetch(0)
  raise unless tx.name==:transaction && tx.block
  tx.block.body.body
end
flag,moved,each,binding=merge[2,4]
raise unless flag.name==:was_headline && flag.value.slice=="!story.subhead?"
cond=moved.value
raise unless moved.name==:moved && cond.predicate.slice=="was_headline" &&
  cond.subsequent.statements.slice=="[]" && each.receiver.slice=="moved" && each.name==:each
query=cond.statements.body.first
raise unless query.slice=="story.topic.stories.excluding(story).order(:id).to_a"
raise unless binding.value.name==:take && binding.value.arguments.arguments.first.slice=="story"
raise unless detach.first.predicate.slice=="story.subhead?" && detach.first.statements.slice=="next story.save!"
raise unless detach[1].name==:take && detach[1].arguments.arguments.first.slice=="story"
nodes={"query"=>query,"updateMoved"=>each.block.body,"action"=>binding.value.arguments.arguments.last,
       "construct"=>detach[1].receiver}
details=nodes.transform_values { |n| [n.location.start_line,n.location.start_offset,n.location.end_offset,
                                       Digest::SHA256.hexdigest(n.slice),n.slice] }
log,status=Open3.capture2e({"LEAN_PATH"=>out},"lean","--run","#{__dir__}/TopicRoute.lean")
raise log unless status.success?
plans=log.lines.grep(/^\[/).map { |l| JSON.parse(l) }.to_h
raise unless plans.values.flatten.uniq.sort==details.keys.sort
withdraw=details.keys.to_h { |k| [k,plans.select { |_,deps| deps.include?(k) }.keys] }
raise unless withdraw=={"query"=>%w[headline empty],"updateMoved"=>["headline"],
                        "action"=>%w[headline empty subhead],"construct"=>["detach"]}
p withdraw
File.write("#{out}/routes.json",JSON.generate([plans,details,withdraw]))
