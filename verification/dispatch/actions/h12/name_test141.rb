require_relative "name140"
def parse(expr)
  parsed = Prism.parse(expr)
  raise unless parsed.success?
  Name140.fragments(parsed.value.statements.body.first)
end
names = ["", "?", "==", "x", "a", "x?","abc", "é", "a\nb", "a.a", "z="]
fragments = [parse(%q{"#{x}?"}),parse(%q{:"a#{x}a"}),parse(%q{"a#{x}b#{y}c"}),parse(%q{"\x3d#{x}\x3d"}),parse(%q{"#{x}#{y}"})]
raise if Name140.possible?(fragments[1],"a")
raise unless Name140.possible?(fragments[3],"==")
raise unless Name140.possible?(parse("unknown"),"==")
total = 0
names.product(names).each do |x,y|
  ["#{x}?","a#{x}a","a#{x}b#{y}c","=#{x}=","#{x}#{y}"].zip(fragments).each do |name,parts|
    raise unless Name140.possible?(parts,name)
    total += 1
  end
end
# A disjoint selector does not exclude a secondary definition.
k = Class.new do
  def self.method_added(name)
    define_method(:score) { :changed } if name == :x?
  end
end
k.define_method("x?") { true }
raise unless k.new.score == :changed
p total
