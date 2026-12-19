require_relative "rest_entry"

def classify(text)
  tree = Prism.parse(text)
  raise unless tree.success?
  RestEntry.test_call(tree.value.statements.body.first,"entries","tail")
end

raise unless classify("entries(:a).move(-2)")==:default
raise unless classify("entries(:a).move(1, tail: [entries(:b)])")==:fixtures
raise if classify("entries(:a).move(0, tail: nil)")
raise if classify("entries(:a).move(0, **options)")
raise if classify("entries(:a).move(0, tail: [other(:b)])")
raise if classify("entries(:a).move(param)")
