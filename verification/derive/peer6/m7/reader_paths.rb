require_relative "../../bridge133"
app,out=ARGV
raise unless Bridge133.sha("#{out}/closed.json")=="7445040c119681d613fab18a47a29bf4aecd576431215f8d0631ef0ee3d7e599"
raise unless Bridge133.sha("#{out}/lobsters.json")=="e0b7b4a30828285fe1e9d426348e2ffc129ea44497ef2b2538fb00a57b2f8aa4"
fields=JSON.load_file("#{out}/closed.json")
sources={}
calls=[]
JSON.load_file("#{out}/lobsters.json").each do |path,digest,_|
  file="#{app}/#{path}"
  raise unless Bridge133.sha(file)==digest
  sources[path]=File.read(file)
  tree=Prism.parse_file(file)
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    calls<<[path,n] if Prism::CallNode===n
    false
  end
end
def field(fs,o,k)
  fs.find{|f|f["owner"]=="::#{o}" && f["name"]==k} or raise k
end
def record(f,path,n,kind,deps)
  f["writes"] << {kind:kind,index:nil,init:false,path:path,line:n.location.start_line,rhs:n.slice,deps:deps}
end
ctors=calls.select{|_,n|n.name==:new && n.receiver&.slice=="Search"}
raise unless ctors.map{|_,n|n.slice}.sort==["Search.new(search_params, @user)","Search.new({results_count: 0}, nil)"]
raise unless ctors.all?{|p,_|p=="app/controllers/search_controller.rb"} &&
  sources.fetch(ctors.first.first).include?("params.permit(:q, :what, :order, :page, :authenticity_token)")
q=field(fields,"Search","q").fetch("writes").fetch(0)
raise unless q["rhs"]=="params[:q]"
q.merge!("kind"=>"textParam","deps"=>%w[constructors permit text],"calls"=>ctors.map{|p,n|[p,n.location.start_line,n.slice]})
schema="#{app}/db/schema.rb"
raise unless File.read(schema).include?('create_table "users", force: :cascade do |t|')
raise unless sources.fetch("app/models/story.rb").include?("has_many :tags,")
calls.each do |path,n|
  case n.name
  when :merge
    next unless n.slice.end_with?(".merge(edit_user_id: @user.id)")
    o={"app/controllers/categories_controller.rb"=>"Category","app/controllers/mod/tags_controller.rb"=>"Tag"}.fetch(path)
    raise unless sources.fetch(path).include?(".update(#{o.downcase}_params)")
    record(field(fields,o,"edit_user_id"),path,n,"userId",%w[merge mass session pk])
  when :attributes=
    next unless n.slice=="@story.attributes = story_params.except(:merge_story_short_id)"
    raise unless sources.fetch(path).match?(/params.require\(:story\).permit\(\s*:title, :url, :description, :moderation_reason,/)
    record(field(fields,"Story","moderation_reason"),path,n,"textParam",%w[mass permit text])
  when :editing_from_suggestions=,:editor=,:fetching_ip=,:tags_was=,:moderation_reason=
    raise unless %w[self @story s].include?(n.receiver.slice)
    rhs=n.arguments.arguments.fetch(0)
    kind,deps=case rhs.slice
    when "nil" then ["nil",[]]
    when "true" then ["true",[]]
    when "@user" then ["sessionUser",%w[session]]
    when "request.remote_ip" then ["remoteIp",%w[ip]]
    when "tags.to_a","@story.tags.to_a" then ["tagArray",%w[association arrayStable]]
    else
      raise rhs.slice unless Prism::StringNode===rhs
      ["literalText",[]]
    end
    record(field(fields,"Story",n.name.to_s.delete_suffix("=")),path,n,kind,deps)
  end
end
data=JSON.parse(JSON.generate(fields))
p data.map{|f|[f["name"],f["writes"].count{|w|w["deps"]}]}.select{|_,c|c>0}
File.write("#{out}/paths.json",JSON.pretty_generate({schema:Bridge133.sha(schema),fields:data}))
deps=data.flat_map{|f|f["writes"].flat_map{|w|w["deps"]||[]}}.uniq
(["none"]+deps).each do |cut|
  rows=data.map do |f|
    f.merge("writes"=>f["writes"].map{|w|w.fetch("deps",[]).include?(cut) ? w.merge("kind"=>"unknown") : w})
  end
  File.write("#{out}/path-#{cut}.json",JSON.generate(rows))
end
