require "tmpdir"
require "open3"
require "json"
Dir.mktmpdir do |d|
  x = {leaf:{contract:"unknown"}}
  p = {leaf:{contract:"present?"}}
  file = "#{d}/control.json"
  File.write(file,JSON.generate([{both:{x:x,y:p}}, {either:{x:x,y:p}},
    {both:{x:p,y:x}}, {either:{x:p,y:x}}, {leaf:{contract:"invented?"}},p]))
  [[],["present?"]].each do |cuts|
    log,ok = Open3.capture2("lean","--run","#{__dir__}/ShortCircuit.lean",file,*cuts)
    expected = cuts.empty? ? ["bool?",nil,nil,nil,nil,"bool"] : Array.new(6)
    raise log unless ok.success? && JSON.parse(log.lines.last) == expected
  end
end
