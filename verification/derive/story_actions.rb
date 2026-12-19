# frozen_string_literal: true
require_relative "keys"
require "open3"

root,pair_dir,key_dir,out = ARGV
Dir.mkdir(out)
pairs = File.realpath("#{pair_dir}/pairs.json")
keys = File.realpath("#{key_dir}/keys.json")
prior = JSON.parse(File.read(pairs)).fetch("arms").first
schema = File.read("#{root}/db/schema.rb")
raise unless Digest::SHA256.hexdigest(schema) == JSON.parse(File.read(keys)).fetch("schema_sha")
rows = Inventory.sources(root)
ids = rows.flat_map do |r|
  (0..r[:params].size).map { JSON.generate([*r.values_at(:key,:path,:sha,:site),_1]) }
end
raise unless ids == prior["actual"].map(&:first)
def witness(rows,key,sha)
  matches = rows.select { _1[:key] == key }
  raise key.inspect unless matches.one? && Digest::SHA256.hexdigest(matches.first[:node].slice) == sha
  matches.first
end

# Fixed lowering witnesses. Keep caller evidence separate from supported callee domains.
sites = {
  hide:"302e21fbc6215f320b1ba8b47032f231249bbe3cbe11662f78d65a1a6089846e",
  unhide:"9c10546c8cbeabc4baa160f3287f89ca20f2807fb401fc3d5bc219f931977246",
  save:"fd250da4e84c300fe75cf1f8eec3dc66a197cbf371c555291a69ee144b7d25c1"
}.map do |name,sha|
  r = witness(rows,["::StoriesController",:instance,name],sha)
  uses = []
  sends = []
  r[:node].body.breadth_first_search do |n|
    if Prism::CallNode === n && %w[HiddenStory SavedStory].include?(n.receiver&.slice)
      sends << {key:["::#{n.receiver.slice}",:singleton,n.name],
        args:n.arguments.arguments.map(&:slice),offset:n.location.start_offset}
    end
    if Prism::CallNode === n && n.receiver&.slice == "story"
      uses << [n.name,n.location.start_line,n.location.start_offset]
    end
    false
  end
  raise unless sends.one?
  r.slice(:key,:site,:path,:sha).merge(uses:uses,send:sends.first)
end

specs = [
  ["ReadRibbon","read_ribbons",:hide_replies_for,"optional","f0f81bdb2808e3fdb5c1ab72ba7e05b53073168303bc68722e3570042424ec5b"],
  ["ReadRibbon","read_ribbons",:unhide_replies_for,"optional","fab31ffd6368bd7e52d8a045604a7027dc8bd6c4f595a7cc7852a58c52540865"],
  ["SavedStory","saved_stories",:save_story_for_user,"direct","71b00b28793f5b36cdd88fa31c6380c56990aa437c82ada6d2e7c8cf53a9e82f"],
  ["HiddenStory","hidden_stories",:hide_story_for_user,"forward","daa85dcd005e110bb1e065d75e505231a54f65dfa60f48838d220c687c4feae5"],
  ["HiddenStory","hidden_stories",:unhide_story_for_user,"forward","d11a6d9112ab094da8ead8c8c11fa5f3fb8b480ceadc49e56d95579d6f52aba0"]
]
plans = []
specs.each do |model,table,name,kind,sha|
  key = ["::#{model}",:singleton,name]
  r = witness(rows,key,sha)
  src = File.read("#{root}/#{r[:path]}")
  raise unless src.start_with?("class #{model} < ApplicationRecord\n") &&
    !src.match?(/private_class_method|self\.table_name/)
  tables = schema.scan(/^  create_table "#{table}".*?^  end$/m)
  raise unless tables.one?
  %w[user story].each do |assoc|
    raise unless tables.first.include?("    t.bigint \"#{assoc}_id\", null: false\n") &&
      src.lines.include?("  belongs_to :#{assoc}\n")
  end
  target = ""
  if kind == "forward"
    tail = r[:node].body.body.last
    target = plans.fetch(plans.index { _1[:key].last == tail.name }).fetch(:ret)
  end
  first,second,ret = ids.select { JSON.parse(_1).first == key.map(&:to_s) }
  raise unless ret && r[:params] == (kind == "forward" ? %w[story user] : %w[story_id user_id])
  plans << {key:key,first:first,second:second,ret:ret,kind:kind,target:target,table:table}
end
base = File.read("#{pair_dir}/arm0.rbs")
deps = %w[schema dispatch save! first_or_initialize find_by associations]
arms = [nil,*deps].map.with_index do |withdraw,i|
  text = base + plans.filter_map do |p|
    next if %w[schema dispatch save!].include?(withdraw)
    direct = p[:kind] == "direct"
    forward = p[:kind] == "forward"
    next if withdraw == (direct ? "first_or_initialize" : "find_by") ||
      (forward && withdraw == "associations")
    args = forward ? "::Story, ::User" : "::Integer, ::Integer"
    "class #{p[:key].first}\n  def self.#{p[:key].last}: (#{args}) -> #{direct ? 'true' : 'true?'}\nend\n"
  end.join
  File.write("#{out}/arm#{i}.rbs",text)
  index = {}
  RBS::Parser.parse_signature(text).last.each do |d|
    raise unless d.members.one?
    m = d.members.first
    k = [d.name.to_s,m.kind.to_s,m.name.to_s]
    raise if index.key?(k) || !m.overloads.one? || m.overloading?
    mt = m.overloads.first.method_type
    raise unless !mt.block && mt.type_params.empty? &&
      ["","::String","::Integer, ::Integer","::Story, ::User"].include?(mt.type.param_to_s)
    index[k] = mt.type.required_positionals.map { _1.type.to_s } + [mt.type.return_type.to_s]
  end
  actual = ids.map do |id|
    key,_,_,_,slot = JSON.parse(id)
    [id,index[key]&.fetch(slot)]
  end
  raise unless actual.count(&:last) == index.values.sum(&:size)
  p [withdraw,actual.count(&:last),index.size]
  {available:deps-[withdraw],actual:actual}
end
first = arms.first
plans.each do |p|
  bad = first[:actual].map(&:dup)
  bad.assoc(p[:ret])[1] = p[:kind] == "direct" ? "true?" : "true"
  arms << first.merge(actual:bad)
end
arms << first.merge(available:deps-["find_by"])
path = "#{out}/actions.json"
rollback = File.read("#{pair_dir}/no_schema.rbs")
File.write("#{out}/no_schema.rbs",rollback)
index = Keys.parse(rollback)
withdrawn = {available:deps-["schema"],actual:ids.map do |id|
  key,_,_,_,slot = JSON.parse(id)
  [id,index[key]&.fetch(slot)]
end}
raise unless withdrawn[:actual].count(&:last) == index.values.sum(&:size)
finder = ids.select { JSON.parse(_1).first == ["::StoryFinder","instance","find_story"] }
raise unless finder.one?
edges = sites.map do |site|
  send = site.fetch(:send)
  plan = plans.find { _1[:key] == send[:key] }
  numeric = plan.fetch(:kind) == "direct"
  raise unless send[:args] == (numeric ? %w[story.id @user.id] : %w[story @user])
  {finder:finder.first,first:plan[:first],second:plan[:second],ids:numeric}
end
facts = %w[stableLocal absentStops dispatch userPresent idsPresent]
probes = [nil,*facts].map do |drop|
  expected = edges.map { drop.nil? || (drop == "idsPresent" && !_1[:ids]) }
  {facts:facts-[drop],expected:expected}
end
File.write(path,JSON.generate({edges:edges,probes:probes,plans:plans,arms:arms,sites:sites,withdrawn:withdrawn}))
log,ok = Open3.capture2("bash","#{__dir__}/joint_lean.sh",path,"actions",pairs,keys)
File.write("#{out}/audit.log",log)
raise log unless ok.success? && JSON.parse(log.lines.last) == [true]*7+[false]*6+[true,false]
puts log.lines.last
