# frozen_string_literal: true
require "json"
raise unless ARGV.size == 2
pairs = ARGV.map do |file|
  rows = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }
  raise unless rows.size == 2 && rows.all? { _1["failed"].empty? }
  before,after = rows
  raise unless before.except("signatures") == after.except("signatures")
  changed = after["signatures"] - before["signatures"]
  extra = ENV["NONLOCAL"] == "1"
  raise unless changed.size == (extra ? 3 : 2) &&
    changed.any? { _1.match?(/def escape: .* -> \(::Integer\)$/) } &&
    changed.any? { _1.match?(/def status: .* -> \(true\)$/) }
  raise unless before["signatures"].size == after["signatures"].size
  counts = rows.map do |r|
    defs = r["signatures"].grep(/def (escape|status|mixed|publish|unknown|uncertain|decide|handle):/)
    raise unless defs.size == 8
    raise unless defs.grep(/def mixed: .* -> untyped$/).one? || (extra && defs.grep(/def mixed: .* -> \(::Symbol \| true\)$/).one?)
    defs.count { !_1.end_with?(" -> untyped\n") }
  end
  p [before["boot"],counts,before["errors"].size]
  raise unless counts == [4,extra ? 7 : 6]
  [before["boot"],counts,changed]
end
raise unless pairs.uniq.one?
