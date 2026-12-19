require "json"
require "prism"
require "rbs"
dir=ARGV.fetch(0)
claims=JSON.load_file("#{dir}/claims.json")
if ARGV[1]=="read"
  rows=RBS::Parser.parse_signature(File.read("#{dir}/lookup.rbs")).last.map.with_index do |mod,i|
    m=mod.members.fetch(0)
    [i*5,mod.name.to_s.delete_suffix("::Behavior::ClassMethods"),m.name,m.overloads.first.method_type].join("\t")+"\n"
  end
  %w[extend singleton].each{|kind|raise kind unless File.read("#{dir}/#{kind}.tsv")==rows.join}
  exit
end
require_relative "loop_release"
raise unless claims==JSON.load_file("#{dir}/claims.json")
targets=[ActionMailer::TestCase,ActionCable::Connection::TestCase,ActionCable::Channel::TestCase,
         ActionView::TestCase,ActionController::TestCase]
sites=claims.flat_map.with_index do |c,i|
  name=c["site"]["name"]
  r=c["expected"]["receiver"]
  ["#{r}.#{name}('StringTest')","::ProbeChild#{i}.#{name}('StringTest')",
   "::ProbeGrandchild#{i}.#{name}('StringTest')","#{r}.#{name}(input)","candidate.#{name}('StringTest')"]
end
source=sites.join("\n")+"\n"
tree=Prism.parse(source)
raise unless tree.success?
out=tree.value.statements.body.map.with_index do |call,index|
  raise unless Prism::CallNode===call && !call.block && call.arguments.arguments.one?
  receiver=call.receiver.slice
  absolute=Prism::ConstantPathNode===call.receiver && receiver.start_with?("::")
  # Explicit receiver set for the straight-line synthetic fixture only.
  resolved=absolute && targets.any?{|k|receiver=="::#{k.name}" && Object.const_get(receiver).equal?(k) && exact_lookup?(k)}
  {index:,text:call.slice,receiver:,name:call.name.to_s,literalInput:Prism::StringNode===call.arguments.arguments.first,resolved:}
end
File.write("#{dir}/sites.rb",source)
File.write("#{dir}/sites.json",JSON.generate(out))
