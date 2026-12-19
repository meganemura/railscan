require_relative "predicate_exit"

def derive(body)
  tree = Prism.parse("def check(items); #{body}; end")
  raise unless tree.success?
  PredicateExit.derive(tree.value.statements.body.first)
end
raise unless derive("items.select { |v| v }.present?")&.first == "bool"
raise unless derive("items.blank? || items.first.nil?")
raise if derive("items&.present?") || derive("items && items.present?")
raise if derive("items.select { return :other }.present?")
raise if derive("items.select { break nil }.present?")
raise if derive("items.present? { break 2 }")
puts "predicate exits OK"
