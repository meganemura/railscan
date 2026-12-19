require_relative "bridge133"
require "open3"
root,lb,prior,out,*cut = ARGV
files = {
  "#{prior}/candidate.rbs"=>"2e5a805488678044d787966d922c76ab74aa94b020d84235098ce4b483668d10",
  "#{prior}/actual.json"=>"3a7ea2307c71603aac1763a124d93950dac2bcc655423860ff7890300f881765",
  "#{lb}/config/initializers/sqlite_functions.rb"=>"45124ebcb85b18f0e754c9e97956ea0b30e220e5a7b1985b7997008a498f961f",
  "#{root}/app/models/topic.rb"=>"2c664eb979c4504c41715916a5f59197799bea4d43180c5dd4e4090bd8055a79",
  "#{root}/app/models/story.rb"=>"5890f4292b35313b4af138340d70dc91de0772be1bb894213c6cce474d3dbbaa",
  "#{root}/app/models/comment.rb"=>"6f32e40e067bab28f1f251874563ea640ba2e877f5c2074807810723158f6020",
  "#{root}/db/schema.rb"=>"4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10"
}
files.each { |path,digest| raise path unless Bridge133.sha(path)==digest }
laws = {
  "sqlite"=>"ordinary persisted integer counters, integer sums, real or integer tag sum, valid UTC conversion and == 1 boolean",
  "numeric"=>"standard arithmetic promotion, Float log/sqrt, round(7) and unary minus preserve Float",
  "decimal"=>"BigDecimal dominates mixed arithmetic, clamp keeps receiver or integer endpoint",
  "dispatch"=>"only pinned callbacks or compatible endpoint calls; pinned abstraction faithful"
}
raise unless (cut-laws.keys).empty?
rule = "#{__dir__}/Score.lean"
log,ok = Open3.capture2e("lean","--run",rule)
raise log unless ok.success? && !log.include?("sorryAx")
confidence,hotness = log.lines.last(2).map(&:strip)
a = JSON.parse(File.read("#{prior}/actual.json"))
rows = Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } } == a.map(&:first)
text = File.read("#{prior}/candidate.rbs")
i = "::Integer"
spec = {
  496=>[{"score"=>i,"flags"=>i},confidence,laws.keys],
  1015=>[{"score"=>i,"tags_hotness_mod"=>"::Integer | ::Float","link_from_author"=>"bool",
          "comment_points"=>i,"merged_score"=>i,"created_at"=>"::ActiveSupport::TimeWithZone"},hotness,laws.keys-["decimal"]]
}
spec.each do |index,(args,ret,deps)|
  r=rows.find { _1[:slots].last[:index]==index }
  owner,side,name=r[:key]
  raise r[:signature].inspect unless side=="singleton" && r[:signature]==args.keys.map { ["keyreq",_1] }
  next unless (cut & deps).empty?
  r[:slots].zip(args.values+[ret]).each do |s,t|
    raise if a[s[:index]].last
    a[s[:index]][1]=t
  end
  params=args.map { |k,v| "#{k}: (#{v})" }.join(", ")
  text << "class #{owner}\n  def self.#{name}: (#{params}) -> (#{ret})\nend\n"
end
Dir.mkdir(out)
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/score.json",JSON.pretty_generate({spec:spec,cut:cut,laws:laws,files:files,rule:Bridge133.sha(rule),log:log,verified:[]}))
p a.count(&:last)
