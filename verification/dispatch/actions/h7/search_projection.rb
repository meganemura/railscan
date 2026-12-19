require "json"
require "rbs"
require "prism"
out=ARGV.fetch(0)
data=JSON.parse(File.read("#{out}/projection.json"))
path="app/models/search.rb"
source=File.read("tmp/allbool/#{path}")
writes=[]
walk=lambda do |n|
  if Prism::InstanceVariableWriteNode===n && n.name==:@invalid_because
    writes<<[n.location.start_line,n.value.slice]
  end
  n.compact_child_nodes.each{|c|walk.call(c)}
end
walk.call(Prism.parse(source).value)
raise unless writes==[[41,"nil"],[46,"reason"]]
raise unless source.include?("attr_reader :invalid_because,")
file="#{out}/sig/sigfactory/search.rbs"
text=File.read(file)
active=data["chosen"].any?{|row|row.first=="::Search#invalid"} && !data["hold"].include?("writes")
if active
  raise unless text.include?("def invalid: (::String reason)")
  text=text.sub("class ::Search\n","class ::Search\n  @invalid_because: ::String?\n")
  text=text.sub("def invalid_because: () ?{ (?) -> untyped } -> untyped","def invalid_because: () ?{ (?) -> untyped } -> ::String?")
end
RBS::Parser.parse_signature(text)
File.write(file+".new",text)
File.rename(file+".new",file)
p [active,writes]
