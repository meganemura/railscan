require_relative "dispatch_ledger"
report,baseline,partial,revoked=ARGV.map { JSON.parse(File.read(_1),symbolize_names:true) }
rows=report.fetch(:rows)
raise unless rows.size==report.dig(:stats,:calls) && rows.none? { _1[:complete] || _1[:rename] }
rows.group_by { _1[:site] }.each_value do |g|
  next if g.one?
  raise unless g.all? { _1[:conditional].nil? && _1[:hold].include?("ambiguous source span") }
end
rows.each do |r|
  raise unless DispatchLedger.dirty?(r,["reload"]) && DispatchLedger.dirty?(r,["unmodeled mutation"])
  raise if DispatchLedger.dirty?(r,[])
end
typed=rows.select { _1[:conditional] }
raise unless typed.any?
typed.group_by { _1[:candidates].first }.each do |contract,group|
  raise unless typed.select { DispatchLedger.dirty?(_1,["contract:#{contract}"]) } == group
end
raise unless baseline[:edits].size==3 && revoked[:edits].empty?
retained=baseline[:edits].reject { _1[:deps].include?("constant:HotspotIndexJob") }
raise unless retained.one? && retained==partial[:edits]
puts "conditional #{typed.size}, global and per-contract revocation checked, enqueue 3 -> 1 -> 0"
