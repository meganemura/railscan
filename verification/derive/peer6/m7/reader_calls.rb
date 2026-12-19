require_relative "reader_inventory"
app,out=ARGV
data=JSON.load_file("#{out}/paths.json")
raise unless Bridge133.sha("#{out}/paths.json")=="22b7ed431523bcdf3162df4e244022223da4f93e1aaf06dfac25625142bc05f8"
fields=data.fetch("fields")
defs=ReaderInventory.sources(app)
rules={
  "Vote.comment_vote_summaries"=>["vote_summary","groupIndex","Vote","comment_vote_summaries",/\.group_by\(&:comment_id\)\z/],
  "@user.ids_replied_to"=>["current_reply","replyMap","User","ids_replied_to",/h = Hash.new \{ false \}.*\.pluck\(:parent_comment_id\).*h\[it\] = true.*\bh\z/m],
  "current_user_reply_parents.has_key?"=>["current_reply","keyTest"],
  "ModMail.create_inviter_discussion!"=>["new_user_acculturation_error","createdMail","ModMail","create_inviter_discussion!",/mail = ModMail.create!.*\bmail\z/m]
}
JSON.load_file("#{out}/lobsters.json").each do |path,digest,_|
  file="#{app}/#{path}"
  raise unless Bridge133.sha(file)==digest
  Prism.parse_file(file).value.breadth_first_search do |n|
    next false unless Prism::CallNode===n && %i[vote_summary= current_reply= new_user_acculturation_error=].include?(n.name)
    rhs=n.arguments.arguments.fetch(0).slice
    _,(key,kind,owner,method,pattern)=rules.find{|start,_|rhs.start_with?(start)}
    raise rhs unless n.name.to_s=="#{key}="
    body=nil
    if owner
      ds=defs.select{|d|d[:key].first=="::#{owner}" && d[:key].last==method}
      raise owner unless ds.one?
      body=ds.first[:node].body.slice
      raise body unless pattern.match?(body)
    end
    f=fields.find{|r|r["name"]==key}
    f["writes"] << {kind:kind,init:false,index:nil,path:path,line:n.location.start_line,rhs:rhs,body:body}
    false
  end
end
File.write("#{out}/calls.json",JSON.pretty_generate(fields))
fields.each do |f|
  if f["writes"].any?{|w|w.key?(:body)}
    f["writes"].each{|w|w[:kind]="unknown" if w[:body]}
  end
end
File.write("#{out}/no_calls.json",JSON.generate(fields))
