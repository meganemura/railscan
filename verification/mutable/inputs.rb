# frozen_string_literal: true

module Inputs
  # 1523 a42db124, before any product checker.
  WRITES = ["a << value", "b.push(value)", "b << value if a.length == 1",
            "b.push(value).pop(0)", "a << value; a.pop", "a.push((b << value; Token.new)); a.pop"].freeze
  VALUES = ["Token.new", "Foreign.new", "other", "nil", "false"].freeze
  # 1522 a2e6b269 test_array_bindings_and_shadowing in original order.
  BINDINGS = [
    "c = [(a << other; Ticket.new)]", "b,c = nil, (a << other; nil)",
    "c = (a << other; nil)", "a = a.push(other)", "a = (a << other; a)",
    "b = a; a = b.tap { |z| z << other }", "a.push(other) if other", "a[0] = other if other",
    "a = [Ticket.new, other]", "b = a; c = b; c << other",
    "b = a if other; b << other", "b = [Ticket.new]; b = a if other; b << other",
    "b = [Ticket.new]; a = b if other; b << other", "b = [Ticket.new]; b, a = a, b if other; b << other",
    "a.define_singleton_method(:pop) { nil }; a << other; a.pop",
    "b = a; b.reverse!", "a.length", "a.size", "a.each { |x| x }", "a.dup", "a.empty?"
  ].freeze
  READS = ["a.each { |x| consume(x) }", "a.each { |a| consume(a) }"].freeze

  def self.each
    WRITES.product(VALUES).each_with_index do |(write, value), i|
      yield :classes, i, "Token", "a=[Token.new]; b=a; #{write.gsub('value', value)}; #{READS.first}"
    end
    BINDINGS.product(READS).each_with_index do |(write, read), i|
      yield :bindings, i, "Ticket", "a = [Ticket.new]; #{write}; #{read}"
    end
  end
end
