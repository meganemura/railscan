# frozen_string_literal: true

# Synthetic receiver provenance only. The oracle enumerates three booleans
# and the foreign object is never a predicate. Run with bundle exec ruby -Ilib.
require "sigfactory"

module Fixture
  class Token
    def stamp = 1
  end
  def self.stamp = :outside
end
rhs = ["flag", "other", "true", "false", "saved", "third"]
mutations = ["", "flag, other = other, flag", "flag, saved = saved, flag", "other = third"] +
  ["flag", "other", "saved"].product(["=", "||=", "&&="], rhs).map { _1.join(" ") }
starts = ["flag ? Token.new : x", "flag ? x : Token.new"]
uses = ["(%s ? Token.new : v).stamp", "(%s ? v : Token.new).stamp", "v = Token.new if %s; v.stamp", "v = Token.new unless %s; v.stamp"]
args = [false, true].repeated_permutation(3).to_a
project = Sigfactory::Project.allocate
index = 0
counts = Hash.new(0)
starts.product(mutations, %w[flag other saved third], uses).each do |start, mutation, test, final|
  body = "v = #{start}; saved = flag; #{mutation}; #{final % test}"
  code = "def run(flag,other,third,x); #{body}; end"
  tree = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("fixture", 1, source: code))
  parents = project.send(:parents_of, tree)
  call = parents.keys.find { |n| n.type == :send && n.children[1] == :stamp }
  guard = Sigfactory::ReceiverPaths.new(parents, ->(node) { node.type == :send && node.children[1] == :new })
  accepted = !guard.lost?(call)
  fun = Fixture.module_eval("->(flag,other,third,x) { #{body} }")
  outcomes = args.map do |row|
    fun.call(*row, Fixture)
  end
  bad = outcomes.include?(:outside)
  counts[[accepted, bad]] += 1
  abort body if accepted && bad
  puts [index, accepted, bad, body].join("\t") if ENV["ROWS"]
  index += 1
end
puts counts.inspect
abort "matrix changed" unless index == 1856 && counts[[false, true]] == 1392
