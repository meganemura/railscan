# frozen_string_literal: true
require "json"
require_relative "tx_normal"
require_relative "write_effect"
ARGV.each do |path|
  a,b,c = File.readlines(path).grep(/^\{/).map { JSON.parse(_1) }
  source = a.fetch("source")
  rows = b.fetch("mid").fetch("calls").map { _1.transform_keys(&:to_sym) }
  derive = ->(text,edges=rows) { WriteEffect.project(text,"Coupon",edges,a["boot"]) }
  proof = derive.call(source)
  raise unless proof.keys.sort == %i[explain explain_count explain_text]
  raise unless proof[:explain][:parameter] == :raw && proof[:explain_text][:normal] == ["::String"]
  ["@issue_reason = false; ","instance_variable_set(:@issue_reason, 1); ","reset; "].each do |prefix|
    raise unless derive.call(source.sub("percent == 2 ?",prefix+"percent == 2 ?")).empty?
  end
  %w[none selected_model percent ==].each do |name|
    raise name unless derive.call(source,rows.reject { _1[:name].to_s == name }).empty?
  end
  raise unless derive.call(source.sub("invalidate(raw)","invalidate(raw); reset")).keys.none?(:explain)
  puts proof[:explain][:deps].size
end
