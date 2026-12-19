# frozen_string_literal: true
require "json"
require "digest"
# Select only after recording every candidate, including all regressions.
# Each checker compares to its own frozen snapshot on the same positions.
out,*files = ARGV
modes = %w[baseline group fresh both]
raise unless files.length == 2
checks = files.map do |file|
  reports = JSON.parse(File.read(file))
  modes << "preserve" if reports.length == 5 && modes.length == 4
  raise unless reports.length == modes.length
  initial = reports.first
  known = ->(r) do
    r["calls"].zip(r["expressions"]).filter_map do |call,(grade,type,*)|
      [call.first,type] if grade == "specified" && type != "T" && !type.start_with?("::_Grouped")
    end
  end
  prior = known.call(initial)
  prior_calls = initial["calls"].map(&:first).tally
  raise unless prior_calls.values.all?(1)
  reports.zip(modes).map do |r,mode|
    raise unless prior_calls == r["calls"].map(&:first).tally && r["reader"] == initial["reader"]
    current = known.call(r).to_h
    changed = prior.reject do |pos,type|
      now = current[pos]
      now == type || (now && pos.last == "where" && now.split(" & ").include?(type))
    end
    admitted = changed.empty? && r["lost"].empty? && r["entries"] == initial["entries"]
    {mode:,admitted:,changed:,lost:r["lost"],diagnostics:r["entries"],reader:r["reader"],
     added:r["added"],gain:current.size-prior.size,artifact:Digest::SHA256.file(file).hexdigest}
  end
end
raise unless checks.map { _1.first[:reader] }.uniq.size == 2
eligible = checks.transpose.select { |pair| pair.all? { _1[:admitted] } }
rank = ->(pair) { [pair.map { _1[:gain] }.min,pair.map { _1[:added].size }.min] }
original = eligible.reject { _1.first[:mode] == "preserve" }.max_by(&rank).first[:mode]
winner = eligible.max_by(&rank).first[:mode]
File.open(out,"wx") { _1.write(JSON.pretty_generate({winner:,original:,checks:,verified:false,
  requires:"same fixture, assumptions, APIs, checker versions and source bytes; discard and recompute on any change"})) }
p [original,winner]
