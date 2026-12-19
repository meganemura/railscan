# frozen_string_literal: true
require_relative "entry_roots"
root,*dirs = ARGV
summaries = dirs.map do |dir|
  inventory = EntryRoots.build(root,dir)
  raise unless inventory[:slots].size == 284 && inventory[:counts]["arg:no observed caller"] == 32
  raise unless inventory[:entry_counts] == {"task"=>1,"delivery"=>1,"mailer"=>2,"attribute protocol"=>4,"unclassified"=>24}
  inventory[:slots].filter_map { |s| [s[:key],s[:ordinal],s.dig(:entry,:source)] if s[:entry] }
end
raise unless summaries.size == 2 && summaries.uniq.one?
