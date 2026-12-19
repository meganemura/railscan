require_relative "experiment"

guard = checker("tmp/late/once/receiver_paths.rb","df9dd000")
totals = Hash.new(0)
%w[times each].product(["a << other","b=a; b << other","a.push(nil)"]).each do |op,edit|
  klass = op == "each" ? "Array" : "Integer"
  wrap = op == "each" ? "[1].each { |i|" : "1.times {"
  target = op == "each" ? "length == 1 && first == 1" : "self == 1"
  caller_src = "def run(other); a=[Ticket.new]; #{wrap} nil; a.each { |x| consume(x) }; #{edit} }; end"
  methods = [Array.instance_method(:each),Integer.instance_method(:times)]
  [false,true].each do |active|
    source = <<~RB
      class Ticket; end
      module Repeat
        refine #{klass} do
          def #{op}
            return super unless #{target}
            yield 1
            yield 1
            self
          end
        end
      end
      class Relay
        #{active ? 'using Repeat' : ''}
        #{caller_src}
      end
    RB
    scope = Module.new
    scope.module_eval(source)
    obj = scope::Relay.new
    seen = []
    obj.define_singleton_method(:consume) { |x| seen << (scope::Ticket === x ? :ticket : :other) }
    obj.run(:foreign)
    raise unless methods == [Array.instance_method(:each),Integer.instance_method(:times)]
    root = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("lex.rb",1,source:source))
    todo = [root]
    parents = {}.compare_by_identity
    sink = nil
    todo.each do |node|
      sink = node.children.last if node.type == :send && node.children[1] == :consume
      node.children.grep(Parser::AST::Node).each { |x| parents[x] = node; todo << x }
    end
    pass = !guard.new(parents,->(n){n.type == :send && n.children[1] == :new}).lost?(sink)
    raise unless seen == (active ? [:ticket,:ticket,:other] : [:ticket])
    totals[[active,pass]] += 1
    puts JSON.generate(op:,edit:,active:,pass:,seen:)
  end
end
warn totals.inspect
