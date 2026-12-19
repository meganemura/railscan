require "json"
require "tmpdir"
require "open3"
plans = JSON.parse(File.read(ARGV.fetch(0)))
story = plans.fetch(5)
raise unless story["ops"] == ["mergeFlat"]*5 + ["keep"]
tests = %w[mergeGrouped escape].flat_map do |change|
  story["ops"].each_index.map do |idx|
    ops = story["ops"].dup
    ops[idx] = change
    story.merge("ops"=>ops)
  end
end
Dir.mktmpdir do |dir|
  path = "#{dir}/mutations.json"
  File.write(path,JSON.generate([story,*tests]))
  log,ok = Open3.capture2("lean","--run","#{__dir__}/CountState.lean",path)
  raise log unless ok.success? && JSON.parse(log.lines.last) == [true]+[false]*12
end
puts "12 grouped or escaped mutations rejected"
