# frozen_string_literal: true
require_relative "reader_cycle"
src = <<~SOURCE
  def primary
    value = read_code
    return value unless value.nil?
    alternate
  end
  def alternate
    value = read_count
    return value unless value.nil?
    primary
  end
SOURCE
hits = {src.index("read_code")=>{reader: :read_code,type:"::String?"},
        src.index("read_count")=>{reader: :read_count,type:"::Integer?"},
        src.index("alternate",src.index("nil?"))=>{targets:[:alternate]},
        src.rindex("primary")=>{targets:[:primary]}}
solve = ->(h) { ReaderCycle.solve(src,h)[:answers] }
answers = solve.call(hits)
raise unless answers.values.all? { _1.settled? && _1.values == Set["::String","::Integer"] }
missing = hits.except(src.rindex("primary"))
raise if solve.call(missing).values.any?(&:settled?)
unknown = hits.merge(src.index("read_count")=>{reader: :read_count,type:"untyped"})
raise if solve.call(unknown).values.any?(&:settled?)
closed = missing.merge(src.index("read_count")=>{reader: :read_count,type:"::Integer"})
raise unless solve.call(closed)[:alternate].values == Set["::Integer"] && solve.call(closed).values.all?(&:settled?)
klass = Class.new do
  attr_accessor :codes,:counts
  def read_code = codes.shift
  def read_count = counts.shift
end
klass.class_eval(src)
[:primary,:alternate].each do |entry|
  ["ok",7].each do |terminal|
    obj = klass.new
    obj.codes = [nil,terminal.is_a?(String) ? terminal : nil]
    obj.counts = [nil,terminal.is_a?(Integer) ? terminal : nil]
    raise unless obj.public_send(entry) == terminal
  end
end
puts answers.inspect
