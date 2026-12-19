# frozen_string_literal: true
require_relative "batch_tuple"
def test_keys(src)
  call = Prism.parse(src).value.statements.body.first
  BatchTuple.project(call,"{ a: ::Integer, b: ::Money? }?")
end
raise unless test_keys("x&.values_at(:b,:a,:b)")[:slots] == ["::Money?","::Integer?","::Money?"]
raise if test_keys("x&.values_at(:a,:c)")
raise if test_keys("x.values_at(:a)")
raise if test_keys("x&.values_at(*fields)")
raise if test_keys("x&.values_at(:a) {}")
if ARGV.first
  assignment = Prism.parse_file(ARGV.first).value.breadth_first_search { Prism::MultiWriteNode === _1 }
  result = BatchTuple.project(assignment.value,"{ vote: ::Integer, reason: ::String }?")
  raise unless result[:slots] == ["::Integer?","::String?"]
end
