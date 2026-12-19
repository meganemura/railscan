require_relative "collection_result"
def method_node(src)
  tree = Prism.parse("def f; #{src}; end")
  raise src unless tree.success?
  tree.value.statements.body.first
end
def infer(src)
  CollectionResult.method_result(method_node(src),
    {["singleton","list"]=>"::Array[::Item]",["instance","label"]=>"::String"},"Item")
end
def field(src)
  CollectionResult.field(method_node(src).body.body.first,{["instance","convert"]=>"::String"})
end
src = '@items = Array(input).map { |x| convert(x) }'
raise unless field(src).first == "::Array[::String]"
raise if field(src.sub("convert(x)","convert(x); nil"))
raise if field(src.sub("convert(x)","break 1"))
raise if field(src.sub("convert(x)","other(x)"))
raise if field(src.sub("convert(x)","convert(y)"))
src = 'if ok; ActiveSupport::Digest.hexdigest list.map(&:label).join("-"); else; ""; end'
raise unless infer(src).first == "::String"
raise if infer(src.sub(":label",":missing"))
raise if infer(src.sub('""',"nil"))
raise unless infer('input.to_s.strip.delete("-").upcase').first == "::String"
raise if infer("input.to_s.strip!")
puts "collection results OK"
