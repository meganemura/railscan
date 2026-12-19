require_relative "page_entries"
root,facts,ledger,run = ARGV
bridge = PageEntries.new(root,facts,ledger)
reports = %w[before after].map { JSON.parse(File.read("#{run}/#{_1}.json")) }
base = bridge.check(reports)
raise unless base.size == 2 && base.all? { _1[:conditional] }
base.each do |r|
  owner = r[:owner]
  test = ->(rows) do
    raise unless rows.reject { _1[:owner] == owner } == base.reject { _1[:owner] == owner }
    raise unless rows.find { _1[:owner] == owner }[:conditional].nil?
  end
  test.call(bridge.check(reports,[owner]))
  reports.each do |report|
    file = report["files"].find { _1["path"] == r[:sites].first.first }
    calls = file["calls"]
    call = calls.find { _1["method_name"] == r[:sites].first[3] }
    calls.delete(call)
    test.call(bridge.check(reports))
    calls.push(call,call)
    test.call(bridge.check(reports))
    calls.pop
    call["start"]["column"] += 1
    test.call(bridge.check(reports))
    call["start"]["column"] -= 1
    call["method_decls"] << "::Other#same"
    begin
      bridge.check(reports)
      raise "accepted ambiguous target"
    rescue RuntimeError => e
      raise unless e.message == "unknown dispatch"
    end
    call["method_decls"].pop
    raise unless bridge.check(reports) == base
  end
end
puts "2 writer revocations, 12 local edge mutations, 4 ambiguous dispatches, restoration OK"
