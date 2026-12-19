require "json"
require "fileutils"
base,audit,out=ARGV
Dir.mkdir(out)
raise unless system("cp","-al",File.realpath(base+"/sig"),out+"/sig")
File.write(out+"/Steepfile",File.readlines(base+"/Steepfile").take(3).join+"  signature \"extra\"\n  check \"sample.rb\"\nend\n")
code=["class InterfaceProbe"]
rbs=["class InterfaceProbe"]
sites={}
JSON.parse(File.read(audit)).each_with_index do |(k,b,t),i|
  owner,_,name,slot=k
  next unless slot=="result"
  {"record"=>owner,"fresh"=>"(#{owner} & #{owner}::_Unsaved)"}.each do |kind,ty|
    var="r#{i}#{kind}"
    code<<"  def test_#{var}(#{var})"
    rbs<<"  def test_#{var}: (#{ty}) -> void"
    code<<"#{var}.#{name}#{name=="approval_code_matches?" ? "(nil)" : ""}"
    sites[code.size]=[owner,name,kind,t]
    code<<"  end"
  end
end
raise unless sites.size==24
code<<"end"
rbs<<"end"
Dir.mkdir(out+"/extra")
File.write(out+"/extra/probe.rbs",rbs.join("\n")+"\n")
File.write(out+"/sample.rb",code.join("\n")+"\n")
File.write(out+"/sites.json",JSON.generate(sites))
Dir.mkdir(out+"/shadow")
File.write(out+"/shadow/override.rbs","class ::Leaf\n  def slug: () -> ::Symbol\nend\n")
File.write(out+"/Steepfile.shadow",File.read(out+"/Steepfile").sub('  signature "extra"', "  signature \"extra\"\n  signature \"shadow\""))
