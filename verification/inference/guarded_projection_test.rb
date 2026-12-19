# frozen_string_literal: true

require "sigfactory"
require_relative "nullable_frames"

# Each entry has a distinct selector. Repeated tests of one arbitrary
# external value must not be treated as independent entry witnesses.
def replay(entries, values, repeated: false)
  sends = entries.map { |literal, flag| "carry(#{literal}, #{flag})" }
  body = sends.pop
  sends.each_with_index { |expr, i| body = "if f#{repeated ? 0 : i}; #{expr}; else; #{body}; end" }
  source = <<~SRC
    class Relay
      def start(f0, f1, f2, outside) = (#{body})
      private
      def visit(item) = carry(item, false)
      def carry(payload, again)
        visit(payload) if again
        payload&.stamp
      end
    end
  SRC
  tree = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("relay.rb", 1, source: source))
  claims = { "carry" => values, "visit" => values }
  NullableFrames.check(tree, claims, constructor: :Token, observer: :stamp)
end

atoms = { "Token.new" => "::Token", "nil" => "nil" }
pairs = atoms.keys.product([true, false])
counts = Hash.new(0)
1.upto(pairs.size) do |size|
  pairs.combination(size) do |entries|
    values = entries.map { |value, _| atoms.fetch(value) }.to_set
    covered = entries.all? { |value, _| entries.include?([value, true]) }
    raise entries.inspect unless replay(entries, values) == covered
    counts[covered] += 1
    next if size == pairs.size
    %w[outside false].each do |unknown|
      raise if replay(entries + [[unknown, false]], values)
      counts[:refused] += 1
    end
  end
end
raise unless counts == { true => 8, false => 7, refused: 28 }
p counts


# If f0 is false the inner truthy path cannot supply nil to visit.
witness = [["nil", true], ["Token.new", true], ["nil", false]]
raise unless replay(witness, atoms.values.to_set)
raise if replay(witness, atoms.values.to_set, repeated: true)
