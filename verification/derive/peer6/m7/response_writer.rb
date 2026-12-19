require "rbs"
require "json"
require "digest"
require "prism"
o=ARGV.fetch(0)
base=File.read("#{o}/frame.rbs")
raise unless Digest::SHA256.hexdigest(base)=="023e516d7cf4fc77eadf6cc04957b1c0390b3a0ef411366a422a413abef25f27"
inv=File.read("#{o}/lobsters.json")
raise unless Digest::SHA256.hexdigest(inv)=="e0b7b4a30828285fe1e9d426348e2ffc129ea44497ef2b2538fb00a57b2f8aa4"
path="app/models/story.rb"
source=File.read("verification/targets/lobsters/#{path}")
sha=Digest::SHA256.hexdigest(source)
raise unless sha==JSON.parse(inv).assoc(path)[1]
tree=Prism.parse(source)
raise unless tree.success?
def uses(n,method=nil,out=[])
  method=n.name if Prism::DefNode===n
  if Prism::CallNode===n && n.receiver&.slice=="@fetched_response"
    out<<[method.to_s,n.location.start_line,n.slice]
  end
  n.compact_child_nodes.each{|c|uses(c,method,out)}
  out
end
sites=uses(tree.value)
raise sites.inspect unless sites==[
 ["fetched_attributes_html",1183,"@fetched_response.body"],
 ["fetched_attributes_pdf",1247,"@fetched_response.body"],
 ["fetched_attributes",1269,"!@fetched_response"],
 ["fetched_attributes",1283,"@fetched_response.nil?"],
 ["fetched_attributes",1285,'@fetched_response["content-type"]']]
raise unless source.lines[207].strip=="attr_writer :fetched_response"
added=<<~RBS
  interface ::_InjectedStoryResponse
    def body: () -> ::String
    def []: ("content-type") -> (::String | nil)
  end
  class ::Story
    def fetched_response=: [X < ::_InjectedStoryResponse] (X) -> X
  end
RBS
file="#{o}/response.rbs"
File.write(file,base+added)
def decode(s)
  RBS::Parser.parse_signature(s).last.last(2).flat_map do |c|
    c.members.map do |m|
      raise unless m.kind==:instance && m.overloads.one?
      [c.name.to_s,m.name.to_s,m.overloads.first.method_type.to_s]
    end
  end
end
decoded=decode(File.read(file))
raise unless decoded==[
 ["::_InjectedStoryResponse","body","() -> ::String"],
 ["::_InjectedStoryResponse","[]",'("content-type") -> (::String | nil)'],
 ["::Story","fetched_response=","[X < ::_InjectedStoryResponse] (X) -> X"]]
File.write("#{o}/response.json",JSON.generate({path:,sha:,sites:,decoded:}))
