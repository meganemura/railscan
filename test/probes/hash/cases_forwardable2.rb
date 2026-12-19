# [name, source, run-time expression, target]: the type written for the target must hold the value.
# The hash in a variable reached with no written read of it: Forwardable forms, delegators, and reflection.
HQ = "  def initialize = @h = { \"a\" => 1 }\n  def get = @h[\"b\"]\n"
FW = "require \"forwardable\"\nclass Q\n  extend Forwardable\n"
CASES = [
  ["F1 def_delegator by a computed name", "#{FW}  def_delegator :\"@#{[:h].first}\", :store\n#{HQ}end\n", "q = Q.new; q.store(\"b\", \"s\"); q.get", "Q#get"],
  ["F2 delegate keyword form", "#{FW}  delegate store: :@h\n#{HQ}end\n", "q = Q.new; q.store(\"b\", \"s\"); q.get", "Q#get"],
  ["F3 SingleForwardable on an object", "require \"forwardable\"\nclass Q\n#{HQ}end\n$q = Q.new\n$q.extend SingleForwardable\n$q.def_delegator :@h, :store\n", "$q.store(\"b\", \"s\"); $q.get", "Q#get"],
  ["F4 def_instance_delegator", "#{FW}  def_instance_delegator :@h, :store\n#{HQ}end\n", "q = Q.new; q.store(\"b\", \"s\"); q.get", "Q#get"],
  ["F5 Forwardable on a subclass", "class Q\n#{HQ}end\nrequire \"forwardable\"\nclass R < Q\n  extend Forwardable\n  def_delegator :@h, :store\nend\n", "r = R.new; r.store(\"b\", \"s\"); r.get", "Q#get"],
  ["F6 delegator alias via send", "#{FW}  send(:def_delegator, :@h, :store)\n#{HQ}end\n", "q = Q.new; q.store(\"b\", \"s\"); q.get", "Q#get"],
  ["F7 instance_variable_get returns the hash", "class Q\n#{HQ}end\n", "q = Q.new; q.instance_variable_get(:@h)[\"b\"] = \"s\"; q.get", "Q#get"],
  ["F8 delegator to a reader of the variable", "#{FW}  attr_reader :h\n  def_delegator :h, :store\n#{HQ}end\n", "q = Q.new; q.store(\"b\", \"s\"); q.get", "Q#get"],
  ["F9 Forwardable extended by a module", "require \"forwardable\"\nmodule Fw\n  def self.included(base)\n    base.extend Forwardable\n    base.def_delegator :@h, :store\n  end\nend\nclass Q\n  include Fw\n#{HQ}end\n", "q = Q.new; q.store(\"b\", \"s\"); q.get", "Q#get"],
  ["F10 def_delegator with a block-returned ivar name", "#{FW}  def_delegator [\"@h\"].first, :store\n#{HQ}end\n", "q = Q.new; q.store(\"b\", \"s\"); q.get", "Q#get"],
]
