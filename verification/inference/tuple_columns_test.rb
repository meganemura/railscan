# frozen_string_literal: true

require "prism"
require "rbs"
require "digest"
require_relative "controller_literals"

def analyze(source)
  ast = Prism.parse(source)
  raise unless ast.success?
  nodes = [ast.value]
  nodes.each { nodes.concat(_1.compact_child_nodes) }
  ControllerLiterals.inventory(nodes,TupleColumns.derive(nodes))
end

source = File.read(ARGV.fetch(0))
if ARGV[1] == "inspect"
  require "json"
  puts JSON.pretty_generate(analyze(source).select { _1.to_s.start_with?("@traffic_") })
  exit
end
types = analyze(source)
raise unless types.transform_values(&:first) == {:@background=>"::String",:@logo=>"::Symbol",:@odds=>"::Integer"}
['[2, :yellow]', '[2, :yellow, params[:color]]', '[2, :yellow, *more]', '[2, :yellow, nil]'].each do |row|
  raise if analyze(source.sub('[2, :yellow, "none"]',row)).key?(:@background)
end
['color = params[:bad]', 'color ||= "X"', '@background = params[:bad]', 'instance_variable_set(:@background, 2)'].each do |mutation|
  raise if analyze(source.sub('break unless',mutation+"; break unless")).key?(:@background)
end
raise unless TupleColumns.contract("::Symbol",:id2name).first == "::String"
raise unless TupleColumns.contract("::String",:upcase).first == "::String"
raise if TupleColumns.contract("::Integer",:id2name)
