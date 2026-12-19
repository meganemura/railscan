# frozen_string_literal: true

# Two separate synthetic programs. No project files are edited.
def version(name, expr)
  type = Class.new
  type.class_eval("def #{name}(flag); #{expr}; end")
  receiver = type.new
  [true, false].map { |flag| receiver.public_send(name, flag) }
end

{ "1" => [[1, 1], [1, 1]],
  "flag ? 1 : __callee__" => [[1, :stamp], [1, :mark]],
  "flag ? 1 : __method__" => [[1, :stamp], [1, :mark]] }.each do |expr, expected|
  values = %i[stamp mark].map { version(_1, expr) }
  raise "unexpected #{values}" unless values == expected
  p [expr, values]
end
