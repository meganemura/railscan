# frozen_string_literal: true
require "json"
require_relative "literal_effect"

ARGV.each do |file|
  a,b,c = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }
  src = a["source"]
  rows = b["mid"]["calls"].map { _1.transform_keys(&:to_sym) }
  run = ->(s,r=rows) { LiteralEffect.derive(s,"Coupon",r,a["boot"]).transform_values { _1[:normal] } }
  facts = run.call(src)
  p facts
  raise unless facts == {use_recovered:["::Integer"],overwritten:["false"],maybe_written:["::String"],missing_write:["false"]}
  reverse = run.call(src.sub("@buffer = value if value","@buffer = value unless value"))
  raise unless reverse.values_at(:maybe_written,:missing_write) == [["false"],["nil"]]
  raise unless run.call(src.sub('read_conditional("ok")','read_conditional(0)'))[:maybe_written] == ["::Integer"]
  raise unless run.call(src.sub('read_conditional("ok")','read_conditional("")'))[:maybe_written] == ["::String"]
  raise if run.call(src,rows.reject { _1[:name] == "perturb" }).any?
  raise if run.call(src.sub("if value","if other"))[:maybe_written]
end
