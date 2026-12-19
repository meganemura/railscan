require "prism"
require_relative "wb_boolean_path"
{
  'x.is_a?(String) && x.match?(pattern)' => true,
  'x.is_a?(String) && y.match?(pattern)' => false,
  'x.is_a?(String) && (x = nil).present? && x.match?(pattern)' => false,
  'x&.present? && !y' => false,
  'x && !y' => false,
  'x.is_a?(String) || x.match?(pattern)' => false,
  'x.is_a?(String) && x.match?(begin; return nil if y; pattern; end)' => false
}.each do |src,expected|
  tree=Prism.parse("def check(x,y); #{src}; end")
  raise src unless tree.success? && BooleanPath.prove(tree.value.statements.body.first.body.body.first,{},[])==expected
end
