require_relative "experiment"
require_relative "scope_gate"
require_relative "../sites/gate"

guard = checker("tmp/late/once/receiver_paths.rb","df9dd000")
totals = Hash.new(0)
%w[times each].product(["a << other","b=a; b << other","a.push(nil)"]).each do |op,edit|
  klass = op == "each" ? "Array" : "Integer"
  wrap = op == "each" ? "[1].each { |i|" : "1.times {"
  target = op == "each" ? "length == 1 && first == 1" : "self == 1"
  caller_src = "def run(other); a=[Ticket.new]; #{wrap} nil; a.each { |x| consume(x) }; #{edit} }; end"
  methods = [Array.instance_method(:each),Integer.instance_method(:times)]
  [:none,:inside,:outside,:after,:sibling,:dead,:header,:inherited,:indirect].each do |mode|
    active = [:inside,:outside,:header,:inherited,:indirect].include?(mode)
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
      #{'using Repeat' if mode == :outside}
      #{'module Other; using Repeat; end' if mode == :sibling}
      #{'class Side < (using Repeat; Object); end' if mode == :header}
      class Relay
        #{'using Repeat' if mode == :inside}
        #{'using Repeat if false' if mode == :dead}
        #{'send(:using, Repeat)' if mode == :indirect}
        #{caller_src}
        #{'using Repeat' if mode == :after}
      end
    RB
    scope = Module.new
    if mode == :inherited
      loader = Module.new
      prelude = source.split("class Relay").first
      loader.module_eval(prelude + "using Repeat; def self.load_in(scope,text); scope.module_eval(text); end")
      loader.load_in(scope,source)
    else
      scope.module_eval(source)
    end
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
    verify_scope = lambda do |(text,origin)|
      ok = pass && ScopeGate.clean?(text,caller_src,fresh:origin)
      {keep:ok,gaps:ok ? [] : [:scope]}
    end
    args = {site:[op,edit],epoch:1,closed:true,roots:[0],inputs:{0=>[source,mode != :inherited]}}
    receipt = DispatchGate.check(**args,&verify_scope)
    permit = receipt[:keep]
    if permit
      more = args.merge(epoch:2,roots:[0,1],inputs:args[:inputs].merge(1=>[source,false]))
      raise if DispatchGate.check(**more,&verify_scope)[:keep]
      raise if DispatchGate.current?(receipt,**more,&verify_scope)
      repaired = more.merge(epoch:3,inputs:{0=>[source,true],1=>[source,true]})
      raise unless DispatchGate.check(**repaired,&verify_scope)[:keep]
    end
    raise unless permit == !active
    raise if ScopeGate.clean?(source,caller_src,fresh:false)
    totals[[mode,pass,permit]] += 1
    puts JSON.generate(op:,edit:,mode:,active:,pass:,permit:,seen:)
  end
end
warn totals.inspect
