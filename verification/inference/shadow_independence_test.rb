# frozen_string_literal: true
require_relative "shadow_independence"
def proof(body)
  fn = Prism.parse("def label; #{body}; end").value.statements.body.first
  ShadowIndependence.derive(fn)&.fetch(:types)
end
raise unless proof("external; self") == ["self"]
raise unless proof("return if skip; external; 'ok'") == ["nil","::String"]
raise unless proof("external; @title = 1") == ["::Integer"]
raise if proof("return external if skip; self")
raise if proof("each { return external }; self")
raise if proof("begin; self; ensure; return external; end")
raise if proof("external; @label ||= 'ok'")
raise if proof("external; other.label")
class Delegate
  def unknown = Object.new
  def label
    unknown
    self
  end
end
first = Delegate.instance_method(:label)
Delegate.define_method(:label) { nil }
object = Delegate.new
raise unless first.bind_call(object).equal?(object) && object.label.nil?
ARGV.each_slice(2) do |pair|
  left,right = pair.map do |path|
    rows = File.readlines(path).grep(/^\{/).map { JSON.parse(_1) }
    stats = rows.shift
    raise unless stats.fetch("candidates") == rows.size
    index = rows.to_h do |row|
      proof = row.dig("origin","proof")
      raise if proof["verified"] || !row["reason"].include?("may replace")
      [row.values_at("owner","name","singleton","path","line"),proof["types"]]
    end
    raise unless index.size == rows.size
    index
  end
  same = left.select { |key,value| right[key] == value }
  p [left.size,right.size,same.size,same.values.tally]
end
