require_relative "forward_catalog"
base,trial,out=ARGV
Dir.mkdir(out)
maps=[]
[base,trial].zip(%w[c2e9f2ea0fa40942b87f1da43803d4079906ebc0d9f2076831960f049c81eb85 311dda42498503a04b0945e2fdb3c49cd0da8c00e79991230fc86a23bd3b500f]).each_with_index do |(dir,sha),i|
  a,b=JSON.parse(pin("#{dir}/effective/effective.json",sha))
  raise unless a==b
  maps<<a.to_h{|x|[x["key"],x.fetch("branches")]}
end
keys=maps.first.keys.select{|k|maps[0][k]!=maps[1].fetch(k)}
raise unless keys.size==9
forms=[""," { 1 }","(1)","(x: 1)","(unknown)","(x: unknown)","(**{})","(*[])","(*[unknown])","(**{x: unknown})","(**{x: 1})","(*[1])","(**kw)","(*pos)"]
a,b=JSON.parse(pin("#{ARGV.fetch(3)}/effective/effective.json","f6c455608275f78c4e7f5f7b468310ab67eec9e2d89e7b241e3022e900c6edf4"))
raise unless a==b
maps<<a.to_h{|x|[x["key"],x.fetch("branches")]}
raise unless keys.all?{|k|maps[2][k]==maps[0][k].map{|t|t.sub("(*bot, **bot)","(**bot)")}}
maps<<maps.first.transform_values{|ts|ts.map{|t|t.sub("(*bot, **bot)","(*bot)")}}
logs=maps.map.with_index do |m,i|
  dir="#{out}/v#{i}"
  FileUtils.mkdir_p("#{dir}/sig")
  File.write("#{dir}/Steepfile","target :sample do\n  signature 'sig'\n  check 'case.rb'\nend\n")
  sig=["module ActiveSupport","  class StringInquirer < String","  end","  class HashWithIndifferentAccess","  end","end"]
  src=["# @type var unknown: untyped","unknown = 1","kw = {x: 1}","pos = [1]"]
  index={}
  keys.each_with_index do |k,j|
    name=JSON.parse(JSON.parse(k).first).last
    raise unless m[k].one?
    sig+=["class Subject#{j}","  def #{name}: #{m[k].first}","end"]
    forms.each_with_index do |form,h|
      src<<"Subject#{j}.new.#{name}#{form}"
      index[src.size]=[j,h]
    end
  end
  File.write("#{dir}/sig/inputs.rbs",sig.join("\n")+"\n")
  File.write("#{dir}/case.rb",src.join("\n")+"\n")
  log,status=Open3.capture2e("steep","check","-j","1",chdir:dir)
  File.write("#{dir}/log",log)
  raise unless status.exitstatus==1 && !log.match?(/^sig\//)
  findings=log.scan(/^case.rb:(\d+):\d+: \[(error|warning)\]/).map{|n,level|[*index.fetch(n.to_i),level]}
  raise unless findings.size==log.scan(/^.*:\d+:\d+: \[(?:error|warning)\]/).size
  p findings.map{|_,h,level|[forms[h],level]}.tally
  findings
end
raise unless File.read("#{out}/v0/case.rb")==File.read("#{out}/v1/case.rb")
File.write("#{out}/findings.json",JSON.generate({keys:,forms:,logs:}))
