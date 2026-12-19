require_relative "aligned_exit"

def infer(source,decl,type,results)
  parsed = Prism.parse("def f; #{source}; end")
  raise source unless parsed.success?
  fn = parsed.value.statements.body.first
  calls = {}
  queue = [fn]
  queue.each do |n|
    queue.concat(n.compact_child_nodes)
    next unless Prism::CallNode === n
    calls[[n.location.start_offset,n.location.end_offset,n.name.to_s]] =
      n.name == :raise ? ["::Kernel#raise","bot"] : [decl,type]
  end
  AlignedExit.derive(fn,calls,{AlignedExit.key(decl)=>{types:results}})&.first
end
raise unless infer("if x; true; else; Model.check(x); end","::Model.check","bool",["bool"]) == "bool"
raise if infer("Model.check(x)","::Model.check","bool",["bool","nil"])
raise if infer("1 * unknown","::Integer#*","::BigDecimal",["::BigDecimal"])
raise unless infer("create!(id: x); rescue; raise", "::Model.create!","::Model",["::Model"]) == "::Model"
raise if infer("create!([x])","::Model.create!","::Model",["::Model"])
raise if infer("create!(**attrs)","::Model.create!","::Model",["::Model"])
raise if infer("raise","::Kernel#raise","bot",["bot"])
raise if infer("maybe&.name","::Model#name","::String",["::String"])
raise if infer("value = nil; items.each { |x| value=x }; value","::Item#name","nil",["nil"])
puts "aligned exit tests OK"
