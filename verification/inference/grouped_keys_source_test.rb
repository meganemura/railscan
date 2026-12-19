# frozen_string_literal: true
require_relative "grouped_keys"
fn = Prism.parse_file(ARGV.fetch(0)).value.breadth_first_search do |n|
  Prism::DefNode === n && n.name == :vote_summary_for
end
plan = GroupedKeys.shape(fn)
raise unless plan[:predicate] == [:user,:is_moderator?]
raise unless plan[:keys].map { _1.receiver.name }.uniq == [:reason]
raise if GroupedKeys.derive(fn,"Story",{},[],nil)
# On a normal early iteration the policy can be false. A later query can
# be true, leaving a counted key without an initialized display group.
flags = [false,true]
counts = {}
groups = {}
key = nil.to_s
counts[key] = 1
groups[key] = [] if flags.shift
raise unless flags.shift && counts.key?(key) && !groups.key?(key)
