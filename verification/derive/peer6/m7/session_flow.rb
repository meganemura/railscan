require_relative "mint_replay"
root,prior,rack,out=ARGV
base=pin(prior,"a4e4978f0068cdd1d76095e7ef968f363e6f417defcbc5a1ef2eb9f392dff43e").lines
pin(rack,"6861a1e1e3adc7487b1892fc172f8165e1327c4aa873b67defd0a9dc9298f5f6")
pins=DATA.readlines.to_h{|l|s,p=l.split;[p,s]}
pins.each{|p,s|pin("#{root}/#{p}",s)}
calls=[]
Dir.glob("#{root}/{app,test,lib}/**/*.rb").sort.each do |file|
  tree=Prism.parse_file(file)
  raise file unless tree.success?
  stack=[tree.value]
  until stack.empty?
    n=stack.pop
    stack.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n && %i[start! resume authenticated_as resume_session start_new_session_for set_authentication_cookie].include?(n.name)
    path=file.delete_prefix("#{root}/")
    raise path unless pins.key?(path)
    calls << [n.name,path,n.location.start_line,n.slice]
  end
end
raise calls.inspect unless calls.map(&:first).tally=={start!:2,resume:1,authenticated_as:2,resume_session:1,start_new_session_for:4,set_authentication_cookie:1}
rules={
  867=>["::String?",[:agent]],870=>["::String?",[:agent,:fixture]],
  865=>["::String",[:remote]],868=>["::String",[:remote,:fixture]],
  139=>["::User",[324,:create,:transfer,:authenticate]],
  138=>["::Session",[139,869,:association,:tap]],
  130=>["::Session",[147,:truth]],
  112=>["::Session",[130,138,:tap]],
  136=>["::Session",[112]]
}
Dir.mkdir(out)
File.write("#{out}/evidence.json",JSON.pretty_generate({pins:pins,rules:rules,calls:calls,
  assumptions:["all call sites in scope incl fixture; no dynamic entry; stock association dispatch",
    "Rack optional HTTP_USER_AGENT via Rails request and default remote_ip string conversion",
    "normal single-record create!, transfer and authentication guarded User, unchanged tap argument and receiver"]}))
[nil,:agent,:remote,:transfer,:truth].each do |cut|
  slots=base.map(&:dup)
  rules.each do |i,(ty,deps)|
    next if deps.include?(cut) || deps.grep(Integer).any?{|j|slots[j-1].include?("untyped")}
    raise unless slots[i-1].sub!(/\tuntyped\n$/,"\t#{ty}\n")
  end
  File.write("#{out}/#{cut||'all'}.tsv",slots.join)
  g=slots.drop(1).group_by{|r|r.split("\t").take(3)}
  p [cut,943-slots.grep(/untyped/).size,g.values.map{|rs|rs.grep(/untyped/).size.then{|n|n==0 ? :full : n==rs.size ? :missing : :partial}}.tally]
end
__END__
030b372dd294692280946880335a43f58f82a420d5589aa9d7dbb40519185ba2  app/models/session.rb
49b593a56cb1bfe69adce50c7d749aaac76cc687db4e57b05254ae8ac5161755  app/controllers/concerns/authentication.rb
5a044269c7840294e382478d4101b4f5fa48695c6ad924fc3fb5b3d29d8d7055  app/controllers/first_runs_controller.rb
793c473b371a40f2df0c9490dcd58749c23d148ad6d6d62a64501c62e0aacf16  app/controllers/sessions/transfers_controller.rb
ac9147cad83b9ab74d60c7ceb06d692f6df315d7cd0a51a2acf46d43bde31bda  app/controllers/sessions_controller.rb
2e7b5ea90a604ea74fb213e6e0519f9a7679379f231b9db8c19e53c311d094be  app/controllers/users_controller.rb
9660a913d5613309608e2422d7acc387efceee285faa39326c1ffb96c341eb46  test/channels/application_cable/connection_test.rb
