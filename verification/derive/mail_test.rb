require "json"
require "tmpdir"
require "open3"
plans = JSON.parse(File.read(ARGV.fetch(0)))
Dir.mktmpdir do |dir|
  path = "#{dir}/negative.json"
  cases = plans.flat_map do |p|
    row = p.fetch("calls").first
    [p.merge("calls"=>[row,[]]),p.merge("calls"=>[row,row.map { _1.merge("ty"=>"nil") }]),
     p.merge("exits"=>["mail","proxy"]),p.merge("exits"=>[])]
  end
  File.write(path,JSON.generate(cases))
  log,ok = Open3.capture2("lean","--run","#{__dir__}/MailFlow.lean",path)
  raise log unless ok.success?
  list = JSON.parse(log.lines.last)
  raise unless list.size == 32
  list.each_slice(4) do |short,mixed,proxy,missing|
    raise unless [short,mixed].all? { _1[0...-1].none? && _1.last == "::Mail::Message" }
    raise if proxy.last || missing.last
  end
end
puts "32 negative cases"
