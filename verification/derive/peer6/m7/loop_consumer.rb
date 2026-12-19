require "json"
require "open3"
dir=ARGV.fetch(0)
Dir.mkdir(dir)
Dir.mkdir("#{dir}/sig")
File.write("#{dir}/Steepfile","target :loop do\n signature 'sig'\n check 'case.rb'\nend\n")
File.write("#{dir}/sig/test.rbs","class Probe\n  def self.i: (Integer) -> void\nend\n")
code="e = [1].each\nProbe.i(Kernel.loop { e.next })\n"
class Probe
  def self.i(x) = x.class
end
[code,code.sub("Kernel.loop { e.next }","[1]")].each_with_index do |src,index|
  raise unless eval(src)==Array
  File.write("#{dir}/case.rb",src)
  log,s=Open3.capture2e("steep","check","-j","1",chdir:dir)
  raw,t=Open3.capture2("scarp","check","--jobs=1","--format=json","--calls",chdir:dir)
  File.write("#{dir}/#{index}.rb",src)
  File.write("#{dir}/#{index}.log",log)
  File.write("#{dir}/#{index}.json",raw)
  f=JSON.parse(raw).fetch("files").find{|file|file["path"]=="case.rb"}
  raise unless [s,t].all?{|status|status.exitstatus==index} && f.fetch("unchecked").empty?
  if index.zero?
    raise unless f.fetch("calls").any?{|call|call["method_name"]=="loop" && call["return_type"]=="bot"}
  else
    raise unless log.include?("case.rb:2:") && f.fetch("diagnostics").any?{|x|x["start"]["line"]==2}
  end
end
