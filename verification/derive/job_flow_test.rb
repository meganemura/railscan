require "json"
require "open3"
require "tmpdir"
jobs = JSON.parse(File.read(ARGV.fetch(0)))
raise unless jobs.size == 8
Dir.mktmpdir do |dir|
  f = "#{dir}/input.json"
  test = lambda do |mutate|
    copy = Marshal.load(Marshal.dump(jobs))
    copy.each { mutate.call(_1) }
    File.write(f,JSON.generate(copy))
    log,ok = Open3.capture2("lean","--run","#{__dir__}/JobFlow.lean",f)
    raise log unless ok.success? && JSON.parse(log.lines.last) == [[false,false]] * jobs.size
  end
  test.call(->(j) { j["edges"].pop })
  test.call(->(j) { j["edges"].last["model"] = "nil" })
  test.call(->(j) { j["sites"] << j["sites"].first; j["edges"] << j["edges"].first })
end
puts "24 rejected"
single = jobs.find { _1["edges"].any? { |e| e["builder"] } }
Dir.mktmpdir do |dir|
  [nil,{"parameters"=>"::Array[::Hash]"},{"noHooks"=>false},{"aliasBuild"=>false},{"mergeHash"=>false}].each do |change|
    copy = Marshal.load(Marshal.dump(single))
    edge = copy["edges"].find { _1["builder"] }
    edge["builder"] = change && edge["builder"].merge(change)
    file = "#{dir}/each.json"
    File.write(file,JSON.generate([copy]))
    log,ok = Open3.capture2("lean","--run","#{__dir__}/JobFlow.lean",file)
    raise log unless ok.success? && JSON.parse(log.lines.last) == [[false,false]]
  end
end
puts "5 rejected"
