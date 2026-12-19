require "json"
raise unless ARGV.size == 4
reports = ARGV.map do |file|
  first,_,proof,last = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }
  before = first.fetch("before")
  after = last.fetch("after")
  raise unless before["failed"].empty? && after["failed"].empty? && before["diagnostics"].empty?
  raise unless proof["mapped"]["result"] == "::Array[bool]" && last["candidate"].include?("def wrapped: () ?{ (?) -> untyped } -> ::Array[bool]")
  raise unless before["calls"].map { _1.values_at("line","name") } == after["calls"].map { _1.values_at("line","name") }
  if last["candidate"].include?("def rows: () ?{ (?) -> untyped } -> untyped")
    raise unless after["diagnostics"].empty? && before["calls"] == after["calls"]
    status = :partial
  else
    raise unless after["diagnostics"].map(&:first) == [17] && after["calls"].last["kind"] == "error"
    status = :rejected
  end
  [status,first["raw"],last["candidate"]]
end
raise unless reports.map(&:first) == [:rejected,:rejected,:partial,:partial] && reports.uniq.size == 2
