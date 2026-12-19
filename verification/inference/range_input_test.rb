require_relative "range_input"

def infer(body)
  tree = Prism.parse('def f(v); "' + body + '"; end')
  raise unless tree.success?
  RangeInput.derive(tree.value.statements.body.first)
end
raise unless infer('#{v[0..3]}-#{v[4...8]}')[:sites].size==2
raise if infer('#{v[0..3]}-#{v.upcase}')
raise if infer('#{v[0..n]}')
raise if infer('#{v[0]}')
raise if infer('#{v[0..3]; return 1}')
raise if infer('#{v&.[](0..2)}')
raise if infer('#{other[0..3]}')
def format_value(v) = "#{v[0..3]}-#{v[4..7]}"
raise unless format_value("abc")=="abc-"
raise unless format_value([1,2])=="[1, 2]-"
raise unless format_value({(0..3)=>false})=="false-"
puts "range input OK"
