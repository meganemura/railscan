# frozen_string_literal: true
require "json"
raise unless ARGV.size == 2
runs = ARGV.map do |path|
  rows = File.readlines(path).grep(/^\{/).map { JSON.parse(_1) }
  raise unless rows.size == 2 && rows.all? { _1["failed"].empty? && _1["signatures"].size == 3 }
  base,updated = rows
  raise unless base.except("signatures") == updated.except("signatures")
  raise unless updated["signatures"].grep(/def external_line: .* -> untyped$/).one?
  counts = rows.map { |r| r["signatures"].count { !_1.end_with?(" -> untyped\n") } }
  raise unless counts == [0,2]
  raise unless updated["signatures"].grep(/def latest_line: .* -> \(::LineItem\)$/).one?
  raise unless updated["signatures"].grep(/def maybe_line: .* -> \(::LineItem \| nil\)$/).one?
  p [base["boot"],counts,base["diagnostics"].size]
  rows.map { _1.except("diagnostics") }
end
raise unless runs.uniq.one?
