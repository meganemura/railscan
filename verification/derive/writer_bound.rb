require_relative "bridge133"
require "open3"
root,prior,out,*cut = ARGV
raise unless Bridge133.sha("#{prior}/actual.json")=="2471ec9a8e060f4add07e169b1b06477a5f238809fb9e4fbc2de6834782e5eb1"
raise unless Bridge133.sha("#{prior}/candidate.rbs")=="d2f2b2d40df1ca5a80d779a8580bbb7e147ba73fed65e042893fb7d7192bf384"
rows = Bridge133.inventory(root)
a = JSON.parse(File.read("#{prior}/actual.json"))
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } } == a.map(&:first)
s = "::String"
opt = "::String | nil"
laws = {
  "super"=>"ordinary ActiveRecord attribute writer returns supplied value on normal completion",
  "find"=>"find_by yields named record or nil; assignments return RHS regardless of setter result",
  "now"=>"Time.current yields Time or ActiveSupport::TimeWithZone",
  "inputs"=>"ordinary calls with indicated argument domains and stable dispatch; pinned body translation"
}
raise unless (cut-laws.keys).empty?
spec = {584=>[[s],"super"],691=>[[opt],"find"],795=>[[opt],"find"],896=>[[],"now"],990=>[[opt],"super"]}
rule = "#{__dir__}/WriterBound.lean"
log,ok = Open3.capture2e("lean","--run",rule)
raise log unless ok.success?
bounds = log.lines.grep(/^\d+=/).to_h { |line| i,t=line.strip.split("="); [Integer(i),t] }
raise unless bounds.keys==spec.keys
text = File.read("#{prior}/candidate.rbs")
plans = spec.map do |id,(args,law)|
  r=rows.find { _1[:slots].last[:index]==id }
  owner,side,name=r[:key]
  raise unless side=="instance" && r[:signature].map(&:first)==["req"]*args.size
  ret=bounds.fetch(id)
  deps=["inputs",law]
  if (deps & cut).empty?
    r[:slots].zip(args+[ret]).each do |slot,t|
      i=slot[:index]
      raise if a[i].last
      a[i][1]=t
    end
    text << "class #{owner}\n  def #{name}: (#{args.join(", ")}) -> (#{ret})\nend\n"
  end
  {slot:id,args:args,method_return:ret,assignment_rhs:name.end_with?("=") ? args.first : nil,
   body:r[:body],deps:deps}
end
Dir.mkdir(out)
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/writer.json",JSON.pretty_generate({plans:plans,laws:laws,cut:cut,log:log,rule:Bridge133.sha(rule),verified:[]}))
p a.count(&:last)
