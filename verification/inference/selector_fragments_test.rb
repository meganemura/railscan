# frozen_string_literal: true
require_relative "selector_fragments"
include SelectorFragments
# Independent prefix enumeration. Avoid a regular expression with
# exponential backtracking in the implementation.
def accepts(parts,word)
  positions = [0]
  parts.each do |p|
    positions = if p
      positions.filter_map { |i| i+p.bytesize if word.byteslice(i,p.bytesize) == p }
    else
      positions.empty? ? [] : (positions.min..word.bytesize).to_a
    end
  end
  positions.include?(word.bytesize)
end
words = (0..5).flat_map { |n| %w[a b].repeated_permutation(n).map(&:join) }
count = 0
(1..5).each do |n|
  [nil,"a","b","aa"].repeated_permutation(n) do |pattern|
    words.each do |word|
      raise [pattern,word].inspect unless accepts(pattern,word) == possible?(pattern,word)
      count += 1
    end
  end
end
p count
['"#{a}_by_#{b}"',':"#{a}_by_#{b}"'].each do |source|
  pattern = fragments(Prism.parse(source).value.statements.body.first)
  raise unless possible?(pattern,"_by_") && possible?(pattern,"read_by_id")
  raise if possible?(pattern,"read")
end
raise if possible?(["aa",nil,"aa"],"aaa")
raise unless possible?(["項",nil,"目"],"項目")
