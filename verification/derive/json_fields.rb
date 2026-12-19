require_relative "bridge133"
require "open3"
root,prior,out,*cut=ARGV
raise unless Bridge133.sha("#{prior}/actual.json")=="09c58721efd98e7e293861c5fec5d29d129224a19ec04aa9a6b0f9f959986663"
raise unless Bridge133.sha("#{prior}/candidate.rbs")=="b0ff9a59402125dd84f525e2e304a3ff17bbf3d49f71012b013cb9fcbfd78592"
raise unless Bridge133.sha("#{root}/db/schema.rb")=="4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10"
a=JSON.parse(File.read("#{prior}/actual.json"))
rows=Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } }==a.map(&:first)
defs=rows.select { _1[:key].last=="as_json" }.to_h { [_1[:key].first.delete_prefix("::"),_1] }
raise unless defs.keys==%w[Comment Message Story Tag Topic User]
s="::String"
i="::Integer"
time=["::Time","::ActiveSupport::TimeWithZone"]
rel="::ActiveRecord::Relation"
nullable=[s,"nil"]
mapping={"string"=>[s],"text"=>[s],"integer"=>[i],"bigint"=>[i],"boolean"=>["bool"],"datetime"=>time,"float"=>["::Float"]}
schema=File.read("#{root}/db/schema.rb")
columns=defs.keys.to_h do |name|
  table=schema.split("create_table \"#{name.downcase.sub(/y$/,"ie")}s\"").fetch(1).split(/^  end/).first
  [name,table.scan(/^    t\.(\w+) "([^"]+)"/).map { |ty,k| [k,ty] }.to_h]
end
laws={
  "dispatch"=>"Pinned complete bodies; ordinary calls, Rails attribute readers, stable inputs; header and root wrapping off",
  "schema"=>"ordinary casted columns including unsaved nil; no alternate projected value types",
  "super"=>"as_json only intersects attribute names; string keys, ordinary JSON scalar conversion; typed-store homepage may be absent",
  "symbols"=>"symbol keys and literal send targets as extracted, no foreign mutations",
  "urls"=>"route helpers yield strings",
  "comments"=>"absent or relation-valued with_comments, default empty options, no Symbol dispatch injection",
  "headline"=>"headline returns Story on successful serialization; comment_count overwritten by Topic",
  "profile"=>"ordinary string typed store and username, SafeBuffer is a String"
}
raise unless (cut-laws.keys).empty?
plans={}
defs.each do |name,r|
  writes=[]
  skipped=[]
  add=lambda { |k,ts,opt=false| writes << {key:k,types:ts.uniq,optional:opt} }
  body=r[:node].body.body
  if %w[Story Comment].include?(name)
    deps=%w[symbols urls]
    body.first.value.elements.each do |node|
      if Prism::SymbolNode===node
        k=node.unescaped
        add.call(k,mapping.fetch(columns[name].fetch(k))+["nil"])
      else
        raise unless node.elements.one?
        pair=node.elements.first
        k=pair.key.unescaped
        types=case k
        when "comment_count" then [i,"nil"]
        when "tags" then ["::Array[::String | nil]"]
        when "comment","description","description_plain","parent_comment","comment_plain","commenting_user","submitter_user" then nullable
        else raise k
        end
        add.call(k,types)
      end
    end
    if name=="Story"
      deps << "comments"
      add.call("comments",[rel],true)
      %w[short_id_url comments_url].each { add.call(_1,[s],true) }
    else
      %w[short_id_url url].each { add.call(_1,[s]) }
    end
  elsif name=="Topic"
    writes=plans.fetch("Story")[:writes].dup
    deps=plans.fetch("Story")[:deps]+["headline"]
    add.call("comment_count",[i,"nil"])
  else
    deps=%w[super profile]
    array=body.first.value
    array=array.arguments.arguments.first.elements.first.value if name=="Tag"
    array.elements.each do |node|
      k=node.unescaped
      unless columns[name].key?(k)
        raise k unless name=="Tag" && k=="permit_by_new_user"
        skipped << k
        next
      end
      col=columns[name].fetch(k)
      types=col=="datetime" ? [s] : mapping.fetch(col)
      add.call("str:"+k,types+["nil"])
    end
    if name=="User"
      add.call("str:karma",[i,"nil"],true)
      add.call("str:homepage",nullable,true)
    end
    scan=lambda do |n,guard|
      if Prism::CallNode===n && n.name==:[]= && n.receiver.slice=="h"
        k=n.arguments.arguments.first.unescaped
        raise k unless %w[author_username recipient_username category about avatar_url invited_by_user github_username mastodon_username].include?(k)
        add.call(k,nullable,guard)
      end
      n.compact_child_nodes.each { scan.call(_1,guard || Prism::IfNode===n) }
    end
    scan.call(r[:node].body,false)
  end
  plans[name]={writes:writes,skipped:skipped,deps:(deps+%w[dispatch schema]).uniq,body:r[:body]}
end
Dir.mkdir(out)
rule="#{__dir__}/JsonFields.lean"
path="#{out}/writes.json"
File.write(path,JSON.generate(plans.values.map { _1[:writes] }))
log,ok=Open3.capture2e("lean","--run",rule,path)
raise log unless ok.success?
bounds=JSON.parse(log.lines.last)
raise unless bounds.size==plans.size
text=File.read("#{prior}/candidate.rbs")
plans.keys.zip(bounds).each do |name,fields|
  plan=plans.fetch(name)
  plan[:fields]=fields
  next unless (plan[:deps]&cut).empty?
  r=defs.fetch(name)
  ret=if fields.any? { _1.first.start_with?("str:") }
    union=fields.flat_map { _1.last.fetch("types") }.uniq.join(" | ")
    "::Hash[::String | ::Symbol, #{union}]"
  else
    "{ "+fields.map { |k,f| "#{f.fetch("optional") ? "?" : ""}#{k}: #{f.fetch("types").join(" | ")}" }.join(", ")+" }"
  end
  args=case name
  when "Tag" then []
  when "Story","Topic" then ["{ ?with_comments: #{rel} } | nil"]
  else ["::Hash[::Symbol, ::Object?] | nil"]
  end
  raise unless r[:signature].map(&:first)==["opt"]*args.size
  r[:slots].zip(args+[ret]).each do |slot,t|
    idx=slot[:index]
    raise if a[idx].last
    a[idx][1]=t
  end
  text << "class ::#{name}\n  def as_json: (#{args.map { "?(#{_1})" }.join(", ")}) -> (#{ret})\nend\n"
  plan[:result]=ret
end
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/serialization.json",JSON.pretty_generate({plans:plans,laws:laws,cut:cut,rule:Bridge133.sha(rule),verified:[]}))
p a.count(&:last)
