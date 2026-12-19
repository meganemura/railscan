# frozen_string_literal: true
require_relative "constructor_roots"
a,b = ARGV.map { JSON.parse(File.read(_1)) }
rows = [a,b].map do |data|
  raise unless data["slots"].size == 284 && data["constructor_counts"] == {"observed constructor"=>7,"no observed constructor"=>7}
  data["slots"].filter_map { |s| [s["key"],s["ordinal"],s.dig("constructor","reason")] if s["constructor"] }
end
raise unless rows.first == rows.last
proof = a["slots"].find { _1["constructor"] }.dig("constructor","partitioned").first
call = proof["call"]
site = [[call["path"],{"line"=>call["line"]},{},"new"],call["kind"],nil,"untyped"]
test = ->(owner,sites,proofs) { ConstructorRoots.classify(owner,sites,proofs)[:reason] }
raise unless test.call("::ActiveModel::Errors",[site],[proof]) == "unresolved"
raise unless test.call("::Other",[site],[proof]) == "no observed constructor"
raise unless test.call("::Other",[site],[]) == "unresolved"
raise unless test.call("::Other",[site,site],[proof]) == "unresolved"
