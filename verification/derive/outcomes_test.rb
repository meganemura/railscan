# frozen_string_literal: true
require_relative "outcomes"

def check(src,tags)
  tree = Prism.parse("def f; #{src}; end")
  raise src unless tree.success?
  exits = Outcomes.collect(tree.value.statements.body.first.body)
  raise exits.inspect unless exits.uniq.sort == tags.sort
end
check('return true if x; false',%w[boolean])
check('return 2 if x; false',%w[integer boolean])
check('return if x; "a"',%w[unknown string])
check('x ? "a" : "b"',%w[string])
check('x&.to_s',%w[unknown])
check('M.where(active: true).group(:x).count',%w[unknown])
check('M.where(active: true).count',%w[Relation.count])
check('x.each { return 1 }; "a"',%w[integer string])
check('x.join(",")',%w[unknown])
check('CACHE_DIR.join("x")',%w[unknown])
check('a.map.join',%w[unknown])
check('a.map { break x }.join',%w[unknown])
check('a.map { |x| x }.join',%w[Enumerable.map.join])
check('a.pluck(:name).join',%w[ActiveRecord.pluck.join])
check('[1,2].join',%w[Array.join])
