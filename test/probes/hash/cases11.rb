# [name, source, run-time expression]: the type written for the target must hold the value.
# Forwardable names the variable as a symbol or string, so no read of it is written.
HQ = "  def initialize = @h = { \"a\" => 1 }\n  def get = @h[\"b\"]\n"
FW = "require \"forwardable\"\nclass Q\n  extend Forwardable\n"
CASES = [
  ["H7 def_delegator on the variable", "#{FW}  def_delegator :@h, :store\n#{HQ}end\n", "q = Q.new; q.store(\"b\", \"s\"); q.get"],
  ["H9 def_delegator with a string", "#{FW}  def_delegator \"@h\", :store\n#{HQ}end\n", "q = Q.new; q.store(\"b\", \"s\"); q.get"],
  ["H10 def_delegators", "#{FW}  def_delegators :@h, :merge!\n#{HQ}end\n", "q = Q.new; q.merge!(\"b\" => \"s\"); q.get"],
  ["H11 instance_delegate", "#{FW}  instance_delegate [:store] => :@h\n#{HQ}end\n", "q = Q.new; q.store(\"b\", \"s\"); q.get"],
  ["H12 def_delegator of an accessor alias", "#{FW}  def_delegator :@h, :itself, :table\n#{HQ}end\n", "q = Q.new; q.table[\"b\"] = \"s\"; q.get"],
]
