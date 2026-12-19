# frozen_string_literal: true
require_relative "bridge133"
require "open3"
root,prior,out,*cut = ARGV
files = {
  "app/models/comment.rb"=>["6f32e40e067bab28f1f251874563ea640ba2e877f5c2074807810723158f6020",[609,611,628]],
  "app/controllers/stories_controller.rb"=>["cca0f6c90d102371da1d8fe839cfcdcd207cedfadd23ba1ed73d891de3947cbd",[339,340,645]],
  "app/views/stories/show.html.erb"=>["94c52100667c7f327228451428c8dd42e0567d0013649b35225ccb47a5ba7b4e",[101,102]],
  "app/models/comment_vote_hydrator.rb"=>["a747ceafa52f8b1c4fdf3fcf4d032a321c443e16337ff4cc5aa6d31fb9a074dc",[52,55,57,59,75,76,77,78,96]],
  "db/schema.rb"=>["4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10",[66]]
}
path = files.map do |file,(sha,lines)|
  source = File.binread("#{root}/#{file}")
  raise file unless Digest::SHA256.hexdigest(source) == sha
  [file,sha,lines.map { [_1,source.lines.fetch(_1-1).chomp] }]
end
log,ok = Open3.capture2("lean","--run","#{__dir__}/WindowCount.lean",*cut)
raise log unless ok.success?
flags,groups = JSON.parse(log.lines.last)
raise unless (cut-groups.flatten).empty? && flags == groups.map { (_1 & cut).empty? }
# Only the window component is strengthened. The outer element assumption
# stays explicit and independent of this particular HTML route.
idxcut = []
idxcut << "window_state" unless flags.first && !cut.include?("size_stable")
idxcut << "unique_target" if cut.include?("target")
Dir.mkdir(out)
raise unless system(RbConfig.ruby,"#{__dir__}/index_transfer.rb",root,prior,"#{out}/base",*idxcut)
a = JSON.parse(File.read("#{out}/base/actual.json"))
rows = Bridge133.inventory(root)
owner = "::CommentVoteHydrator::StoryThreadWindow"
members = []
picked = []
[["initialize",["hydrator","from","size"],["::CommentVoteHydrator","::Integer","::Integer"]],
 ["empty?",[],["bool"]]].each_with_index do |(name,args,types),i|
  next unless flags.fetch(i)
  defs = rows.select { _1[:key] == [owner,"instance",name] }
  raise unless defs.one? && defs.first[:params] == args
  refs = defs.first[:slots].take(types.size)
  raise unless refs.size == types.size
  refs.zip(types).each do |s,type|
    raise unless a.fetch(s[:index]) == [s[:id],nil]
    a[s[:index]][1] = type
    picked << [s[:index],type,groups[i]]
  end
  members << (i.zero? ? "  private def initialize: (#{types.join(", ")}) -> void" : "  def empty?: () -> bool")
end
fragment = members.empty? ? "" : "class #{owner}\n#{members.join("\n")}\nend\n"
decoded = RBS::Parser.parse_signature(fragment).last.flat_map do |d|
  raise unless d.name.to_s == owner
  d.members.flat_map do |m|
    f = m.overloads.first.method_type.type
    if m.name == :initialize
      raise unless m.visibility == :private && f.return_type.to_s == "void"
      f.required_positionals.map { _1.type.to_s }
    else
      raise unless m.name == :empty?
      [f.return_type.to_s]
    end
  end
end
raise unless decoded == picked.map { _1[1] }
text = File.read("#{out}/base/candidate.rbs")+fragment
RBS::Parser.parse_signature(text)
counts = rows.map do |r|
  n = r[:slots].count { a.fetch(_1[:index]).last }
  n.zero? ? :none : n == r[:slots].size ? :full : :partial
end.tally
counts.merge!(derived:a.count(&:last),total:a.size,verified:[])
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/window.json",JSON.pretty_generate({path:path,cut:cut,flags:flags,groups:groups,
  rules:Bridge133.sha("#{__dir__}/WindowCount.lean"),audit:log,added:picked,counts:counts}))
p counts
