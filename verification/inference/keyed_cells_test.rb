require_relative "keyed_cases"
require_relative "keyed_cells"
s = KeyedCases::SOURCE
instance = Class.new.class_eval(s+"\nOptions.new")
facts = Prism.parse(s).value.statements.body.first.body.body.to_h { [_1.name,KeyedCells.infer(s,_1)] }
raise unless facts.select { !_2 }.keys == [:conditional,:other]
raise unless facts[:required][:raises] == ["::KeyError"] && facts[:optional][:normal].include?("nil")
[nil,false,0,"s",Object.new].each do |x|
  facts.each do |name,p|
    next unless p
    begin
      value = instance.public_send(name,x)
      type = value.nil? ? "nil" : "::#{value.class}"
      raise name.to_s unless p[:normal].include?(type)
    rescue KeyError
      raise unless p[:raises].include?("::KeyError")
    end
  end
end
raise unless instance.conditional("s") == "s" && instance.other("s") == "s"
["h[x] = 3","touch(h)", "h[:v] = x if x", "copy = h; copy[:v] = x", "h = {**x}"].each do |stmt|
  source = "def call(x); h = {v: 1}; #{stmt}; h.fetch(:v); end"
  raise stmt if KeyedCells.infer(source,Prism.parse(source).value.statements.body.first)
end
generics = Prism.parse(s).value.statements.body.first.body.body.to_h { [_1.name,KeyedCells.infer(s,_1,polymorphic:true)] }
raise unless generics[:conditional][:normal] == ["::Integer","X"] && generics[:other][:normal] == ["X"]
raise unless generics[:conditional][:variables] == [:x] && generics[:other][:variables] == [:x]
["def read(x); h = {k: x}; h[:k] = nil if x; h[:k]; end",
 "def read(x); h = {}; h[:k] = x if x; h[:k]; end"].each do |src|
  result = KeyedCells.infer(src,Prism.parse(src).value.statements.body.first,polymorphic:true)
  raise unless result[:normal] == ["X","nil"]
end
