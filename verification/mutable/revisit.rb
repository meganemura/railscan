# frozen_string_literal: true
# Generated in a fresh namespace. The only difference in each pair is
# the unconditional reset before observing the current array.
if ARGV.first
  require "digest"
  require "steep"
  peer = File.expand_path(ARGV.fetch(0))
  raise "peer" unless Digest::SHA256.file(peer).hexdigest == "e5826e18040a2b30324053ac4bb75894d4506078508eca48154a75b14b8f5922"
  require peer
end

def guard(src)
  root = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("repeat.rb",1,source:src))
  parents = {}.compare_by_identity
  todo = [root]
  sink = nil
  todo.each do |node|
    sink = node.children.last if node.type == :send && node.children[1] == :consume
    node.children.grep(Parser::AST::Node).each { |child| parents[child] = node; todo << child }
  end
  raise "site" unless sink
  !Sigfactory::ReceiverPaths.new(parents, ->(n) { n.type == :send && n.children[1] == :new }).lost?(sink)
end
peer_stats = Hash.new(0)
edits = {
  "a << other" => ".edit false (.push .outside)",
  "b=a; b << other" => ".copy true false,.edit true (.push .outside)",
  "a.push(nil)" => ".edit false (.push .null)"
}
puts "import Revisit\nopen Mutable Mutable.Revisit Observer"
stats = Hash.new(0)
%w[times each].product(edits.keys, [false,true], [:ordinary,:twice,:four,:redo]).each do |op,edit,reset,mode|
  klass, wrapper, guard = if op == "each"
    ["Array","[1].each { |i|","length == 1 && first == 1"]
  else
    ["Integer","1.times {","self == 1"]
  end
  n = {ordinary: 1, twice: 2, four: 4, redo: 2}.fetch(mode)
  definition = <<~RB
    class Ticket; end
    module Repeat
      refine #{klass} do
        def #{op}
          return super unless #{guard}
          #{"yield 1; " * n}
          self
        end
      end
    end
    class Relay
      #{%i[twice four].include?(mode) ? "using Repeat" : ""}
      def run(other)
        a = [Ticket.new]
        count = 0
        #{wrapper}
          #{reset ? "a.replace([Ticket.new])" : "nil"}
          a.each { |x| consume(x) }
          #{edit}
          count += 1
          #{"redo if count < 2" if mode == :redo}
        }
        count
      end
    end
  RB
  before = [Integer.instance_method(:times),Array.instance_method(:each)]
  space = Module.new
  space.module_eval(definition)
  relay = space::Relay.new
  seen = []
  relay.define_singleton_method(:consume) do |x|
    seen << (x.nil? ? ".nilValue" : space::Ticket === x ? ".token" : ".external")
  end
  raise "visit count" unless relay.run(:other) == n
  raise "lookup changed" unless before == [Integer.instance_method(:times),Array.instance_method(:each)]
  peer_stats[[reset,mode,guard(definition),seen.all?(".token")]] += 1 if ARGV.first
  stats[[reset,seen.all?(".token")]] += 1
  puts "example : run #{reset} (List.replicate #{n} ⟨[],[#{edits.fetch(edit)}]⟩) start = [#{seen.join(',')}] := by decide +kernel"
end
warn stats.inspect
warn peer_stats.inspect if ARGV.first

# Identical wrapper and source text, but the inner methods are refined.
# Global instance_method probes do not establish either required fact.
body = "def run(other); a=[Ticket.new]; a << other; 1.times { a.replace([Ticket.new]); a.each { |x| consume(x) } }; end"
snapshot = [Array.instance_method(:replace),Array.instance_method(:each)]
[nil, "def replace(xs); self; end", "def each; yield :other; self; end"].each do |effect|
  scope = Module.new
  definition = <<~RB
    class Ticket; end
    module Inner
      refine Array do
        #{effect}
      end
    end
    class Relay
      using Inner
      #{body}
    end
  RB
  scope.module_eval(definition)
  relay = scope::Relay.new
  seen = []
  relay.define_singleton_method(:consume) { |x| seen << (scope::Ticket === x) }
  relay.run(:other)
  warn [effect,guard(definition),seen].inspect if ARGV.first
  raise "unexpected refinement" unless (seen == [true]) == effect.nil?
  raise "lookup changed" unless snapshot == [Array.instance_method(:replace),Array.instance_method(:each)]
end
