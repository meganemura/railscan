require_relative "../../bridge133"
app,out=ARGV
raise unless Bridge133.sha("#{out}/calls.json")=="7ab4fe39cf04cca6ce64e4af1284f8e2647b8935b87f7bbb3fdd56ffc100cbd4"
fields=JSON.load_file("#{out}/calls.json")
schema=File.read("#{app}/db/schema.rb").split('create_table "votes",').fetch(1).split(/^  end/).first
raise unless schema.match?(/t.integer "vote".*null: false/) && schema.match?(/t.string "reason".*null: false/)
sources={}
rules={
  "votes[@comment.id]"=>"voteIndex", "@votes[comment.id]"=>"voteIndex",
  "{vote: 1}"=>"voteLiteral", "@vote_summaries[comment.id]"=>"groupIndex",
  "@current_user_reply_parents.key?(comment.id)"=>"keyTest",
  "action"=>"literalText","nil"=>"nil",
  "Vote.where(user_id: @user.id, story_id: comment.story_id, comment_id: comment.id).first"=>"firstVote"
}
writes=[]
JSON.load_file("#{out}/lobsters.json").each do |path,digest,_|
  file="#{app}/#{path}"
  raise unless Bridge133.sha(file)==digest
  sources[path]=File.read(file)
  next unless %w[app/controllers/comments_controller.rb app/models/comment_vote_hydrator.rb app/models/topic.rb].include?(path)
  Prism.parse_file(file).value.breadth_first_search do |n|
    guard=Prism::CallOrWriteNode===n
    name=guard ? n.write_name : (n.name if Prism::CallNode===n)
    next false unless %i[current_vote= topic_change_action=].include?(name) ||
      (guard && %i[current_reply= vote_summary=].include?(name))
    rhs=(guard ? n.value : n.arguments.arguments.fetch(0)).slice.gsub(/\s+/," ")
    key=name.to_s.delete_suffix("=")
    owner=key=="topic_change_action" ? "::Story" : "::Comment"
    f=fields.find{|r|r["name"]==key && r["owner"]==owner}
    w={"kind"=>rules.fetch(rhs),"index"=>nil,"init"=>false,"path"=>path,
       "line"=>n.location.start_line,"rhs"=>rhs,"guard"=>guard,"receiver"=>n.receiver.slice}
    f.fetch("writes")<<w
    writes<<w
    false
  end
end
raise unless writes.size==10 && writes.count{|w|w["guard"]}==3
raise unless sources.fetch("app/models/vote.rb").include?("memo[v.comment_id] = {vote: v.vote, reason: v.reason}")
topic=sources.fetch("app/models/topic.rb")
raise unless topic.include?('take(story, merged_into_action)') && topic.include?('take(story, "unmerged from another story")') && topic.include?('"merged into #{headline.short_id} (#{headline.title})"')
File.write("#{out}/flow.json",JSON.pretty_generate(fields))
writes.each{|w|w["kind"]="unknown" if w["guard"]}
File.write("#{out}/flow_cut.json",JSON.generate(fields))
