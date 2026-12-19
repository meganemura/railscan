require_relative "guard_copy"
source = "def pick(order)\n  copy = order\n  return false if order.blank?\n  use(copy)\nend\n"
values = {"::ActiveRecord::Core#blank?"=>"false","::NilClass#blank?"=>"true"}
calls = [{line:3,name:"blank?",reached:values.keys,kind:"typed"}]
contracts = {boot:"a",values:}
proof = GuardCopy.normalize(source,"a",calls,contracts) or raise
raise unless proof[:text] == source.sub("order.blank?", "copy.blank?")
raise if GuardCopy.normalize(source,"b",calls,contracts)
raise if GuardCopy.normalize(source,"a",calls*2,contracts)
raise if GuardCopy.normalize(source,"a",[calls.first.merge(reached:["::Order#blank?"])],contracts)
raise if GuardCopy.normalize(source,"a",calls,contracts.merge(values:values.invert))
["copy = nil; ","order = nil; ","change; "].each do |op|
  changed = source.sub("return",op+"return")
  raise if GuardCopy.normalize(changed,"a",calls,contracts)
end
