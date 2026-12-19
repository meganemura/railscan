# frozen_string_literal: true
require_relative "block_writes"

def result(body)
  source = Prism.parse("a.map { |x,y| #{body} }")
  raise unless source.success?
  block_exit(source.value.statements.body.first.block)&.fetch(:result)
end

raise unless result("if y; x = 1; else; x = 's'; end; x") == "::Array[::Integer | ::String]"
raise unless result("x = nil; x = 1 unless y; x") == "::Array[::Integer | nil]"
raise unless result("x = 1 if y; x").nil?
raise unless result("x = 1; if y; x = y; end; x").nil?
raise unless result("x = 1 if y; x = 's'; x") == "::Array[::String]"
raise unless result("x = 1; y = x; x = nil; y") == "::Array[::Integer]"
raise unless result("x = 1; if y; return x; end; x").nil?
raise unless result("x = 1; if (x = y); x = 2; end; x").nil?
raise unless result("if y; x = 1; else; x = nil; end; y = x; x = 's'; y") == "::Array[::Integer | nil]"

# Independent path enumeration over a closed grammar. A missing write
# leaves the incoming origin, which may itself be unknown.
values = {""=>nil,"x = 1"=>"::Integer","x = 's'"=>"::String","x = nil"=>"nil","x = y"=>nil}
count = 0
values.keys.repeated_permutation(4) do |initial,left,right,tail|
  types = [left,right].map do |arm|
    reaching = [initial,arm,tail].reject(&:empty?).last
    values[reaching]
  end
  expected = "::Array[#{types.uniq.sort.join(' | ')}]" unless types.include?(nil)
  actual = result("#{initial}; if y; #{left}; else; #{right}; end; #{tail}; x")
  raise [initial,left,right,tail,expected,actual].inspect unless expected == actual
  count += 1
end
p count
