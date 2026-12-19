require_relative "bridge133"
require "open3"
root,prior,out,*cut=ARGV
raise unless Bridge133.sha("#{prior}/actual.json")=="45b1c632020127ce2a6bd5955cd5a5772fe6a23751e0e5ef92815f107f8813e4"
raise unless Bridge133.sha("#{prior}/candidate.rbs")=="81bce24db6efccdc9a694b34072b9cebd3e3af653b3207c0047639726232b910"
a=JSON.parse(File.read("#{prior}/actual.json"))
rows=Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } }==a.map(&:first)
defs=rows.to_h { [_1[:slots].last[:index],_1] }
laws={
 dispatch:"ordinary ActiveRecord and ActionView dispatch",
 query:"persisted records or integer IDs; relation selects Story primary key; homogeneous arrays",
 saved:"no dirty writes to loaded Vote values, NOT NULL schema, ordinary casts",
 capture:"normal Rails capture buffer and concat, no buffer replacement or nonlocal return",
 render:"restricted domain of ordinary partial paths and partial option hashes; only successful render paths"
}
text=File.read("#{prior}/candidate.rbs")
plans=[]
vote=defs.fetch(1128)
raise unless vote[:signature]==[["req","user"],["req","stories"]]
raise unless vote[:node].slice.include?("Vote.where(user_id: user, story_id: stories,") &&
  vote[:node].slice.include?("votes[v.story_id] = {vote: v.vote, reason: v.reason}")
schema=File.read("#{root}/db/schema.rb").split('create_table "votes",').fetch(1).split(/^  end/).first
%w[user_id story_id vote reason].each do |key|
  raise unless schema.lines.any? { _1.include?("\"#{key}\"") && _1.include?("null: false") }
end
ret=a[1128].last
raise unless ret=="::Hash[::Integer, { vote: ::Integer, reason: ::String }]"
args=["::User | ::Integer","::Array[::Story] | ::Array[::Integer] | ::ActiveRecord::Relation"]
plans << {id:1128,args:args,ret:ret,deps:%w[dispatch query saved],body:vote[:body]}
if (plans.last[:deps]&cut).empty?
  args.each_with_index { |t,i| raise if a[1126+i].last; a[1126+i][1]=t }
  text << "class ::Vote\n  def self.votes_by_user_for_stories_hash: (#{args.join(", ")}) -> (#{ret})\nend\n"
end
debug=defs.fetch(337)
raise unless debug[:signature]==[["rest","args"]] && debug[:node].slice.include?("concat render(*args)")
arg="::String | { partial: ::String }"
result="::ActiveSupport::SafeBuffer"
plans << {id:337,args:[arg],ret:result,deps:%w[dispatch render capture],body:debug[:body]}
if (plans.last[:deps]&cut).empty?
  raise if a[336].last || a[337].last
  a[336][1]=arg
  a[337][1]=result
  text << "module ::CabinetHelper\n  def debug_render: (*(#{arg})) -> (#{result})\nend\n"
end
Dir.mkdir(out)
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/query.json",JSON.pretty_generate({plans:plans,laws:laws,cut:cut,verified:[]}))
p a.count(&:last)
