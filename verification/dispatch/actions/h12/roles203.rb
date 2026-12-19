require "json"
require "digest"
require "prism"
root=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
roles={
  story:%w[can_be_seen_by_user? can_have_suggestions_from_user? disownable_by_user? is_flaggable? is_editable_by_user? is_hidden_by_user? is_saved_by_user? is_undeletable_by_user? public_similar_stories url_is_editable_by_user? vote_summary_for],
  comment:%w[is_deletable_by_user? is_disownable_by_user? is_editable_by_user? is_flaggable? is_undeletable_by_user? undelete_for_user]
}
names=roles.values.flatten.uniq
edges=[]
pins={}
Dir["#{root}/app/**/*.rb","verification/targets/lobsters/app/views/**/*.erb"].sort.each do |file|
  src=File.read(file)
  pins[file]=Digest::SHA256.hexdigest(src)
  if file.end_with?(".erb")
    names.each do |name|
      src.lines.each_with_index do |line,i|
        next unless line.match?(/(?<!\w)#{Regexp.escape(name)}(?!\w)/)
        raise line unless line.include?("#{name}(@user)")
        edges<<[file,i+1,name,"@user"]
      end
    end
    next
  end
  tree=Prism.parse(src)
  raise if tree.failure?
  stack=[tree.value]
  while n=stack.pop
    stack.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n && names.include?(n.name.to_s)
    arg=n.arguments&.slice
    raise n.slice unless arg=="@user" || (arg=="self" && file.end_with?("/models/user.rb")) || (arg=="user" && file.end_with?("/models/story.rb"))
    edges<<[file,n.location.start_line,n.name.to_s,arg]
  end
end
rows=[]
roles.each do |model,methods|
  body=File.read("tmp/pre203#{model}.rbs")
  methods.each do |name|
    deps=%W[closed_#{model} stable_dispatch #{name}]
    type="::User?"
    if %w[is_hidden_by_user? is_saved_by_user? undelete_for_user].include?(name)
      type="::User"
      deps<<(name=="undelete_for_user" ? "before_400" : "truthy_load_votes")
    end
    candidates=edges.select{|e|e[2]==name}
    raise name if candidates.empty?
    deps<<"view_user" if candidates.any?{|e|e.first.end_with?(".erb")}
    deps<<"authenticated_or_nil" if candidates.any?{|e|e.first.end_with?(".rb") && e.last=="@user"}
    deps<<"lexical_user" if candidates.any?{|e|e.last=="self"}
    deps.concat(%w[public_similar_stories view_user authenticated_or_nil]) if candidates.any?{|e|e.last=="user"}
    active=!held.intersect?(deps)
    rows<<{model:,name:,deps:,type:,active:,candidates:}
    next unless active
    raise name unless body.sub!("def #{name}: (untyped user)","def #{name}: (#{type} user)")
  end
  File.write("#{root}/sig/sigfactory/#{model}.rbs",body)
end
File.write("#{root}/roles203-proof.json",JSON.pretty_generate({pins:,rows:,held:}))
p [edges.size,rows.size]
