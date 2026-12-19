# frozen_string_literal: true
require "prism"
require_relative "option_domain"
require File.join(File.realpath(ARGV.first),"app/services/query_options")
[{}, {category:nil},{category:[]},{category:"invalid"},{category:"orders",sort:"age"}].each do |values|
  q = QueryOptions.new(values)
  raise unless [:products,:orders].include?(q.bucket) && [:age,:price,:recent].include?(q.ordering)
end
raise unless QueryOptions.allocate.bucket.nil?
# Counterexample to assuming a public argument provides a stable lookup.
unstable = Object.new
reads = ["orders","outside"]
unstable.define_singleton_method(:[]) { |k| reads.shift if k == :category }
raise unless QueryOptions.new(unstable).bucket == :outside
code = "@a = %w[x y].include?(data[:a]) ? data[:a].to_sym : :none"
parse = ->(s) { OptionDomain.match(Prism.parse("data = {}; " + s).value.statements.body.last) }
raise unless parse.call(code)[:values] == %w[none x y]
raise if parse.call(code.sub("data[:a].to_sym","data[:b].to_sym"))
raise if parse.call(code.sub("%w[x y]","choices"))
raise if parse.call(code.sub(":none","unknown"))
