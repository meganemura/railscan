require "tmpdir"
require "open3"
root,prior=ARGV
src=File.read("#{prior}/candidate.rbs")
["","?{ (::Comment?) -> void } ","{ (::Comment) -> void } "].each do |replacement|
  Dir.mktmpdir do |dir|
    mutated=src.sub("def each: () { (::Comment?) -> void } ->","def each: () #{replacement}->")
    raise if src==mutated
    File.write("#{dir}/candidate.rbs",mutated)
    FileUtils.cp("#{prior}/actual.json",dir)
    log,ok=Open3.capture2e(RbConfig.ruby,"#{__dir__}/whole_ledger.rb",root,dir,"#{dir}/out")
    raise log if ok.success? || !log.include?("implicit yield mismatch")
  end
end
puts "3 implicit block mutations rejected"
