require "nokogiri"
require "active_support/core_ext/object/blank"
base,all,none,guard,name,value=ARGV
def sig(root,owner)
  File.read(root+"/"+owner+".rbs")
end
%w[html_scrubber embed_provider].each do |owner|
  raise unless sig(base,owner)==sig(none,owner)
  raise unless sig(all,owner)!=sig(base,owner)
  raise unless sig(name,owner)==sig(owner=="html_scrubber" ? base : all,owner)
  raise unless sig(value,owner)==sig(owner=="embed_provider" ? base : all,owner)
end
raise unless sig(guard,"embed_provider").sub("self.parse: (untyped src)","self.parse: (::String src)")==sig(all,"embed_provider")
nodes=Nokogiri::XML('<root><item/><item label=""/><item label="one"/></root>').root.element_children
raise unless nodes.map { _1["label"] }==[nil,"","one"]
raise unless nodes.flat_map(&:attribute_nodes).all? { _1.name.is_a?(String) }
parse=->(v){v unless v.blank?}
raise unless nodes.filter_map { parse.call(_1["label"]) }==["one"]
# Open entry: nonblank is insufficient without the input bound.
raise unless parse.call(1)==1
