require_relative "block_next"
def parse(s)
  tree=Prism.parse("def go(x); transaction do; #{s}; end; end")
  raise unless tree.success?
  BlockNext.split(tree.value.statements.body.first)
end
result=parse("next x.save! if done; items.each { next if found }; finish")
raise unless result && result.last.map { |_,b| b.equal?(result.first.block) }==[true,false]
raise if parse("items.each { next x.save! }; finish")
raise if parse("next x.save! if done; break 42; finish")
raise if parse("next x.save! if done; return 'other'; finish")
raise if parse("next x.save! if done; next 42; finish")
raise if parse("x = other; next x.save! if done; finish")
puts "nearest block OK"
