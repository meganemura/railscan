# Compare only generated closed expressions with MRI. No fixture code runs.
require "prism"
require_relative "value"
require_relative "skip"

def parse_expr(src)
  result = Prism.parse(src)
  raise src unless result.success?
  result.value.statements.body.fetch(0)
end

{"if true; a; else; b; end" => :b, "unless nil; a; else; b; end" => :b,
 "unless true; a; else; b; end" => :a}.each do |src, name|
  raise src unless Skip.children(parse_expr(src)).map(&:name) == [name]
end
classes = {NilClass => :nil, FalseClass => :false, TrueClass => :true,
           Array => :array, Hash => :hash, Integer => :integer, Float => :float,
           String => :string, Symbol => :symbol}
atoms = %w[nil false true [] {} 8 1.5 "s" :x]
total = 0
atoms.product(atoms).each do |a, b|
  ["(#{a} && #{b})", "(#{a} || #{b})", "(v = #{a}; #{b})",
   "(if flag; #{a}; else; #{b}; end)", "(unless flag; #{a}; else; #{b}; end)"].each do |src|
    inferred = Value.classes(parse_expr(src))
    actual = [true, false].map { |flag| classes.fetch(eval(src, binding).class) }.uniq
    raise [src, actual, inferred].inspect unless inferred && inferred.sort == actual.sort
    total += 1
  end
end
["(flag && 1)", "(flag || 1)", "(if flag; 1; else; input; end)",
 "(v = 1; v)", "(v = 1; binding.local_variable_set(:v, false); v)"].each do |src|
  raise src if Value.classes(parse_expr(src))
end
puts "#{total} generated expressions, 5 refusals"
