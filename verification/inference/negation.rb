# frozen_string_literal: true

# Counterexample to treating ! on bool as built-in negation.
prefix = ["v = (flag ? Token.new : other); ", "v = (flag ? other : Token.new); "]
rhs = ["", "flag = !flag;", "flag = true;", "flag = false;", "flag = other;", "flag, other = other, flag;", "flag = !flag if flag;", "[1].each { flag = !flag };", "flip = flag; flag = !flip;", "flag ||= other;", "flag &&= false;", "v, flag = v, !flag;", "binding.local_variable_set(:flag, !flag);"]
variants = [
  "%s (flag ? v : Token.new).stamp",
  "%s (flag ? Token.new : v).stamp",
  "%s v = Token.new if flag; v.stamp",
  "%s v = Token.new unless flag; v.stamp"
]
cases = prefix.product(rhs, variants).each_with_index.map { |(p,v,t),i| ["probe_#{i}",p+(t % v)] }.to_h
code = "class Token; def stamp = 1; end\nclass Collector\n"+cases.map{|n,b| " def #{n}(flag,other); #{b}; end"}.join("\n")+"\nend\n"
ordinary = Module.new
ordinary.module_eval(code)
# Lexical refinement; unrelated code retains ordinary negation.
class FlipScope
  module Identity
    refine TrueClass do
      def ! = true
    end
    refine FalseClass do
      def ! = false
    end
  end
  using Identity
  def self.load_probe(source)
    Module.new.tap { _1.module_eval(source) }
  end
end
changed = FlipScope.load_probe(code)
outside = Object.new
def outside.stamp = :foreign
moves = Hash.new(0)
cases.each do |name,body|
  next unless body.include?("!")
  results = [ordinary,changed].map do |space|
    [true,false].map { |flag| space::Collector.new.public_send(name,flag,outside) }.include?(:foreign)
  end
  moves[results] += 1
  puts body if results == [false,false]
end
p moves
abort "lost a counterexample" unless moves[[false, true]] == 22 && moves.values.sum == 48
