# frozen_string_literal: true
require "tmpdir"
require "open3"
root,base = ARGV
original = File.read("#{base}/candidate.rbs")
pair = "you: ::User?, user: ::User"
[
  [pair,"user: ::User, you: ::User?",true],
  [pair,"user: ::User?, you: ::User",false],
  [pair,"you: ::User?, target: ::User",false],
  [pair,"you: ::User?, user: ::User, ?other: bool",false],
  ["?from_scratch: bool","from_scratch: bool",false],
  ["def avatar_url: (?::Integer)","def avatar_url: (::Integer)",false]
].each do |before,after,expected|
  Dir.mktmpdir do |dir|
    File.write("#{dir}/actual.json",File.read("#{base}/actual.json"))
    test = original.sub(before,after)
    raise if test == original
    File.write("#{dir}/candidate.rbs",test)
    log,ok = Open3.capture2e(RbConfig.ruby,"#{__dir__}/whole_ledger.rb",root,dir,"#{dir}/check")
    raise log unless ok.success? == expected
    raise log unless expected || log.match?(/keyword mismatch|key not found|avatar_url/)
  end
end
puts "keyword reorder accepted, five signature changes rejected"
