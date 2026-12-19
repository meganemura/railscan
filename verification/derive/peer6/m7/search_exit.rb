require "prism"
require "rbs"
require "json"
require "digest"
dir,mode=ARGV
def signatures(file)
  rows=RBS::Parser.parse_signature(File.read(file)).last.select{|d|d.name.to_s=="::Search"}.flat_map do |d|
    d.members.map do |m|
      raise unless m.overloads.one? && m.kind==:instance && !m.visibility
      [m.name.to_s,m.overloads.first.method_type.to_s]
    end
  end
  raise unless rows.to_h.size==rows.size
  rows.to_h
end
if mode
  rel="::ActiveRecord::Relation"
  combined="() -> (#{rel} | ::Array[::Topic])"
  expected={"invalid"=>"(::String) -> #{rel}","perform_comment_search!"=>"() -> #{rel}",
            "perform_story_search!"=>combined,"perform!"=>combined,"results"=>combined}
  raise unless signatures("#{dir}/search.rbs")==expected
  exit
end
path="verification/targets/lobsters/app/models/search.rb"
raise unless Digest::SHA256.file(path).hexdigest=="e5a770d7218b0b8eab8de38d9416699c2fc1c78f79cac53a2fac509d817ea02d"
tree=Prism.parse_file(path)
raise unless tree.success?
names=%w[invalid perform_comment_search! perform_story_search! perform! results]
defs=tree.value.statements.body.first.body.body.grep(Prism::DefNode).select{|n|names.include?(n.name.to_s)}.to_h{|n|[n.name.to_s,n]}
exits=[]
%w[comment story].each do |kind|
  body=defs.fetch("perform_#{kind}_search!").body
  body.breadth_first_search do |n|
    if Prism::ReturnNode===n
      c=n.arguments.arguments.fetch(0)
      raise unless Prism::CallNode===c && c.name==:invalid && !c.receiver &&
        c.arguments.arguments.one? && Prism::StringNode===c.arguments.arguments.first
      exits<<"#{kind}.invalid"
    end
    false
  end
end
dispatch=defs.fetch("perform!").body.body
raise unless dispatch.first.slice=="return (@results = searched_model.none) if q.blank? || parse_tree.blank?"
exits<<"searched_model.none"
raise unless dispatch.last.slice.split==%w[if what == :stories perform_story_search! else perform_comment_search! end]
raise unless defs.fetch("invalid").body.body.last.slice=="@results = searched_model.none"
raise unless defs.fetch("results").body.slice=="@results ||= perform!"
comments=defs.fetch("perform_comment_search!").body.body.last(3).map{|n|n.name.to_s}
tail=defs.fetch("perform_story_search!").body.body.last
stories=[]
while Prism::CallNode===tail
  stories.unshift(tail.name.to_s)
  tail=tail.receiver
end
raise unless tail.slice=="query"
page=signatures("#{dir}/roots20.rbs").fetch("page")
models={}
{"Topic"=>"2c664eb979c4504c41715916a5f59197799bea4d43180c5dd4e4090bd8055a79",
 "Story"=>"5890f4292b35313b4af138340d70dc91de0772be1bb894213c6cce474d3dbbaa",
 "Comment"=>"6f32e40e067bab28f1f251874563ea640ba2e877f5c2074807810723158f6020"}.each do |owner,digest|
  file="verification/targets/lobsters/app/models/#{owner.downcase}.rb"
  raise unless Digest::SHA256.file(file).hexdigest==digest
  klass=Prism.parse_file(file).value.statements.body.grep(Prism::ClassNode).find{|k|k.constant_path.slice==owner}
  c=klass.body.body.grep(Prism::CallNode).select{|n|n.name==:scope && n.arguments.arguments.first.slice==":for_presentation"}
  raise unless c.one?
  lam=c.first.arguments.arguments.fetch(1)
  raise unless Prism::LambdaNode===lam
  args=lam.parameters&.parameters&.compact_child_nodes || []
  raise unless args.all?{|n|Prism::RequiredParameterNode===n}
  models[owner]={owner:owner,arity:args.size,line:c.first.location.start_line,sha:digest}
end
def scope_fact(node,models,origin)
  raise unless node.name==:for_presentation && !node.block
  root=origin
  root=root.receiver while Prism::CallNode===root
  owner=root.slice
  models.fetch(owner).merge(model:owner,actual:node.arguments&.arguments&.map(&:slice)||[])
end
story_body=defs.fetch("perform_story_search!").body.body
comment_body=defs.fetch("perform_comment_search!").body.body
story=scope_fact(story_body.last.receiver,models,story_body.first.value)
comment=scope_fact(comment_body.first.value,models,comment_body.first.value)
File.write("#{dir}/scope_sources.json",JSON.pretty_generate(models))
facts={story:,comment:,exits:,comments:,stories:,reader:page,methods:names.map{|n|defs.fetch(n).name.to_s}}
File.write("#{dir}/search_exits.json",JSON.pretty_generate([facts,facts.merge(exits:exits.drop(1)),
  facts.merge(comments:["limit","offset","query"]),facts.merge(stories:stories.reverse),
  facts.merge(reader:"() -> (::Integer | nil)"),facts.merge(story:story.merge(models.fetch("Story"))),facts.merge(story:story.merge(actual:[])),facts.merge(comment:comment.merge(models.fetch("Story"))),facts.merge(story:story.merge(model:"Story"))]))
