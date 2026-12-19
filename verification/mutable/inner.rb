# frozen_string_literal: true

require "sigfactory"
require "scarp"
require "sigfactory/scarp_project"
require "steep"
require "digest"
require "tmpdir"
require_relative "lexical"
path = File.expand_path(ARGV.fetch(0))
raise unless Digest::SHA256.file(path).hexdigest == "e5826e18040a2b30324053ac4bb75894d4506078508eca48154a75b14b8f5922"
require path

puts "import Inner\nopen Mutable Mutable.Inner Observer"
["other", "Ticket.new"].each do |value|
  body = "def run(other); a=[Ticket.new]; a << #{value}; 1.times { a.replace([Ticket.new]); a.each { |x| consume(x) } }; end"
  ["", "def replace(xs); self; end", "def each; yield :other; self; end"].each do |effect|
    src = <<~RB
      class Ticket; end
      module Inner
        refine Array do
          #{effect}
        end
      end
      class Relay
        using Inner
        #{body}
        def consume(x) = x
      end
    RB
    scope = Module.new
    scope.module_eval(src)
    relay = scope::Relay.new
    seen = []
    relay.define_singleton_method(:consume) { |x| seen << (scope::Ticket === x) }
    relay.run(:foreign)
    decoded = Lexical.decode(src,isolated:true) or raise "unknown unit"
    look,a = decoded
    raise "default must reject" if Lexical.decode(src)
    [src.sub("using Inner","using Other"),src.sub("1.times","2.times"),
     src.sub("refine Array do","refine Array do; def other; nil; end;"),
     src.sub("class Relay","class Side < (using Inner; Object); end; class Relay"),
     src.sub("a.each","hook; a.each"),src.sub("a.replace","a.clear; a.replace")].each do |altered|
      raise "bad lowering" if Lexical.decode(altered,isolated:true)
    end
    tags = seen.map { _1 ? ".token" : ".external" }
    puts "example : observe #{look} #{a} = [#{tags.join(',')}] ∧ " \
         "permits true [#{look}] #{a} = #{seen.all?} ∧ permits false [#{look}] #{a} = false := by decide +kernel"
    root = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("sample.rb",1,source:src))
    parents = {}.compare_by_identity
    todo = [root]
    sink = nil
    todo.each do |node|
      sink = node if node.type == :send && node.children[1] == :consume
      node.children.grep(Parser::AST::Node).each { |child| parents[child] = node; todo << child }
    end
    Dir.mktmpdir do |dir|
      File.write("#{dir}/Steepfile", "target :app do\n disable_collection\n signature 'source.rbs'\n check 'sample.rb'\nend\n")
      File.write("#{dir}/sample.rb", src)
      File.write("#{dir}/source.rbs", "class Ticket\nend\nmodule Inner\nend\nclass Relay\n  def run: (untyped) -> untyped\n  def consume: (untyped) -> untyped\nend\n")
      [Sigfactory::Project,Sigfactory::ScarpProject].each do |backend|
        calls = backend.new(dir).calls(["sample.rb"]).select { _1.name == "consume" }
        raise unless calls.one?
        call = calls.first
        guard = Sigfactory::ReceiverPaths.new(parents, ->(n) { n.type == :send && n.children[1] == :new })
        result = guard.guard(call, sink)
        raise "wrong baseline" unless call.kind == "typed" && result.arguments.first.last == "::Ticket"
        warn [value,effect,backend,seen,call.kind,call.arguments,result.arguments].inspect
      end
    end
  end
end
