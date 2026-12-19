require "sigfactory"
require "sigfactory/scarp_project"
include Sigfactory
root,out=ARGV
target=Parameters::Method.new(owner:"::Box",name:"pack",parameters:[Facts::Parameter.new(kind:"req",name:"value")],callers:["::Box"],open:nil)
scarp=ScarpProject.calls_from(JSON.parse(File.read(root+"/scarp.json"))["files"].first)
project=Project.new(root)
steep=project.calls(["app/box.rb"])
raise unless project.failed.empty?
one=->(a){raise a.size.to_s unless a.one?;a.first}
evidence=[scarp,steep].map do |calls|
  direct=one[calls.select{|c|c.name=="pack"}]
  raise direct.inspect unless direct.kind=="typed" && direct.reached==["::Box#pack"]
  [5,6,7,8,9,10,13].map do |line|
    candidate=one[calls.select{|c|c.line==line && Parameters::BY_NAME.include?(c.name)}]
    d=one[Parameters.decide_public([target],[direct,candidate],[],{})]
    [line,candidate.to_h,d.to_h]
  end
end
File.write(out,JSON.generate(evidence))
evidence.each{|rows|p rows.map{|line,c,d|[line,c[:name],d[:type]]}}
