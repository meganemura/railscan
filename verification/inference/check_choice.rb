# frozen_string_literal: true
require_relative "parameter_projection"
require "prism"
dir = ARGV.fetch(0)
Dir.mkdir(dir)
src = <<~SOURCE
  class SelectionProbe
    def pick(flag, first, second:) = flag ? first : second
    def left_value = pick(0, "a", second: 2)
    def right_value = pick(nil, "a", second: 2)
    def both(flag) = pick(flag, "a", second: 2)
    def uncertain(flag, data) = pick(flag, data, second: 2)
    def fixed(data) = pick(false, data, second: 2)
  end
SOURCE
File.write("#{dir}/probe.rb",src)
defs = Prism.parse(src).value.statements.body.first.body.body
plans = {}
defs.each { |fn| plans[fn.name] = ParameterProjection.derive(fn,plans) }
before = defs.map { |fn| "def #{fn.name}: (#{CallShape.arguments(CallShape.shape(fn))}) -> untyped" }
after = defs.map do |fn|
  next plans[fn.name][:signature] if plans[fn.name]
  types = ParameterProjection.bind(plans[:pick],fn.body.body.first)
  raise unless types
  "def #{fn.name}: (#{CallShape.arguments(CallShape.shape(fn))}) -> (#{Array(types).join(' | ')})"
end
[before,after].zip(%w[before after]).each do |methods,mode|
  File.write("#{dir}/#{mode}.rbs","class SelectionProbe\n  #{methods.join("\n  ")}\nend\n")
end
# The two narrow returns require call-site evidence unavailable to this checker.
# Preserve both results separately, including the rejected overload experiment.
over = after.dup
over[0] = "def pick: [Left, Right] (::Integer, Left, second: Right) -> Left\n          | [Left, Right] (nil | false, Left, second: Right) -> Right\n          | [Left, Right] (untyped, Left, second: Right) -> (Left | Right)"
partial = after.each_with_index.map { |method,i| [1,2,5].include?(i) ? before[i] : method }
[over,partial].zip(%w[over partial]).each do |methods,mode|
  File.write("#{dir}/#{mode}.rbs","class SelectionProbe\n  #{methods.join("\n  ")}\nend\n")
end
