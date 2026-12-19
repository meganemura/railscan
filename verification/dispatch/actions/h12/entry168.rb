require "prism"
require "json"
require "digest"
root=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
file="app/controllers/stories_controller.rb"
src=File.read("#{root}/#{file}")
digest=Digest::SHA256.hexdigest(src)
raise unless digest=="cca0f6c90d102371da1d8fe839cfcdcd207cedfadd23ba1ed73d891de3947cbd"
base=File.read(ENV.fetch("CHAIN_INPUT","tmp/pre168.tsv"))
taken=base.split("\0").find{|r|r.lines.first.chomp==file}.split("\n\n").first.lines.drop(1).map(&:to_i)
proof=[]
rows=[]
paths={
  %i[show load_user_votes]=>%w[fresh_controller first_bang around_track_or_skip stable_yield],
  %i[destroy edit undelete update]=>%w[find_user_story first_or_nil redirect_performed halt_before_action],
  %i[unvote upvote flag disown]=>%w[story_finder normal_story_or_nil truthy_assignment abrupt_failure]
}
tree=Prism.parse(src)
raise if tree.failure?
walk=lambda do |n,scope,parent|
  scope=n.name if Prism::DefNode===n
  if Prism::InstanceVariableReadNode===n && n.name==:@story && Prism::CallNode===parent && parent.receiver.equal?(n)
    offset=n.location.start_offset
    pair=paths.find{|k,_|k.include?(scope)}
    if pair && !taken.include?(offset)
      deps=pair.last+%w[closed_entries stable_story persisted standard_lookup]
      topic=parent.name==:topic
      deps+=%w[after_create_topic populated_fk no_bypass no_stale_association] if topic
      active=!deps.intersect?(held)
      proof<<{scope:,offset:,line:n.location.start_line,method:parent.name,deps:,active:}
      rows<<["#{offset}", "@story", "::Story", ("::_PopulatedTopic" if topic)].compact.join("\t") if active
    end
  end
  n.compact_child_nodes.each{|c|walk.call(c,scope,n)}
end
walk.call(tree.value,nil,nil)
File.write("#{root}/entry168-proof.json",JSON.pretty_generate({file:,digest:,proof:}))
File.write("#{root}/entry168.tsv",[file,*rows].join("\n")+"\n\n"+src)
File.write("#{root}/pre168.tsv",base)
File.write("#{root}/sig/dispatch1526.rbs",File.read("tmp/pre169.rbs")+(rows.any?{|r|r.end_with?("_PopulatedTopic")} ? "\ninterface _PopulatedTopic\n  def topic: () -> ::Topic\nend\n" : ""))
ARGV.replace([root,"pre168","entry168"])
load File.join(__dir__,"merge_sites.rb")
