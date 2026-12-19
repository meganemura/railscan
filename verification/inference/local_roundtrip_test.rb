require_relative "local_roundtrip"
src = 'a = Box.new("x"); b = a.pack; c = Box.unpack(b); compare(a.value,c.value)'
def infer(src)
  tree = Prism.parse(src)
  raise unless tree.success?
  LocalRoundtrip.trace(tree.value.statements,"Box","value","pack","unpack").map { _1[:kind] }
end
raise unless infer(src)==[:direct,:restored]
raise unless infer(src.sub("unpack(b)","unpack(input)")).empty?
raise unless infer(src.sub("c =","b = input; c =")).empty?
raise unless infer(src.sub("c =","change(b); c =")).empty?
raise unless infer(src.sub("c =","if flag; b = input; end; c =")).empty?
raise unless infer(src.sub("a.pack","a&.pack")).empty?
raise unless infer(src.sub("compare(","compare(effect(),")).empty?
