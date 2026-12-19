require_relative "forward_catalog"
links,calls,lookup,out=ARGV
rows=JSON.parse(pin(links,"2da297d162d4cd79b76d50da61780cda58c76fbbeee8e761f1c8301b36524068"))
sites=JSON.parse(pin(calls,"bc960432d3fc728588c4d49d01faeec0549ff8753b2d7eab2b35d041746fdd98")).take(26)
cases=JSON.parse(pin(lookup,"4446907ff22ffb3149c468271daf34e42ef49b900701acfe1009cfb19b94afbb"))
packets=cases.take(78).map.with_index do |entry,i|
  call=sites[i%26]
  found=rows.select{|key,r|key.last==call["method"] && !key[1].end_with?("::_View")}
  raise unless found.one?
  key,row=found.first
  {lookup:entry,yieldSite:row,caller:call,owner:key[1].delete_prefix("::"),name:call["method"],methodName:key.last}
end
bad=packets.last(26).flat_map do |x|
  [x.merge(owner:"Other"),x.merge(name:"other"),x.merge(methodName:"other"),
    x.merge(caller:x[:caller].merge("args"=>["Other"]))]
end
Dir.mkdir(out)
File.write("#{out}/packets.json",JSON.generate(packets+bad))
Dir.chdir(out) do
  %w[HelperLookup ViewYield BlockCaller].each do |name|
    core=File.read("#{__dir__}/#{name}.lean").split(/^def main /,2).first
    File.write("#{name}Core.lean",core)
    abort unless system("lean","-o","#{name}Core.olean","#{name}Core.lean")
  end
  log,ok=Open3.capture2e({"LEAN_PATH"=>Dir.pwd},"lean","--run","#{__dir__}/HelperBind.lean","packets.json")
  raise log unless ok.success? && !log.include?("sorryAx")
  scores=JSON.parse(log.lines.last)
  raise unless scores.last(bad.size).none? && scores.size==182
  counts=scores.first(78).each_slice(26).map{|s|s.count(true)}
  raise unless counts==[16,17,26]
  p [counts,bad.size]
end
