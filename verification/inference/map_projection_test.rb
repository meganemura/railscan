# frozen_string_literal: true
# Ambiguity, bounds and shared inputs prevent isolating the yield variable.
require_relative "map_projection"
project = Object.new.extend(MapProjection)
check = lambda do |*sigs|
  project.block_project(sigs.map { RBS::Parser.parse_method_type(_1) },"::Array[untyped]","::String")
end
plain = "[T] () { (::Integer) -> T } -> ::Array[T]"
raise unless check.call(plain,"() -> ::Enumerator[::Integer, ::Array[untyped]]") == "::Array[::String]"
raise if check.call(plain,plain)
[
  "[T < ::Integer] () { (::Integer) -> T } -> ::Array[T]",
  "[T] (?T) { (::Integer) -> T } -> ::Array[T]",
  "[T] () { (T) -> T } -> ::Array[T]",
  "[T] () { (::Integer) -> T? } -> ::Array[T]",
  "[T] () ?{ (::Integer) -> T } -> ::Array[T]",
  "[T] () { (::Integer) -> T } -> ::Hash[::String, T]",
  "[T] () { (::Integer) -> T } -> ::Array[untyped]",
  "[T] () { (::Integer) -> ::Array[T] } -> ::Array[T]"
].each { |s| raise s if check.call(s) }
raise if project.block_project([RBS::Parser.parse_method_type(plain)],"::Array[::Integer]","::String")
puts "block projection checks ok"
