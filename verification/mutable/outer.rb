# frozen_string_literal: true

require "digest"
require_relative "once"
require "sigfactory"
require "scarp"
require "sigfactory/scarp_project"
require "tmpdir"

def load_guard(path, expected)
  raise "peer" unless Digest::SHA256.file(path).hexdigest == expected
  space = Module.new
  space.module_eval(File.read(path))
  space::Sigfactory::ReceiverPaths
end
old = load_guard(ARGV.fetch(0),"dfa834aed9230c4d7284c5f29d262f988a13d689c875b91797b1f14f2d9f05f4")
current = load_guard(ARGV.fetch(1),"170d55a196d9d230b6c23827995b837797c4c505766778ddd2b9875e55eb9e53")

def disposition(klass, src, call)
  root = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("outer.rb",1, source: src))
  parents = {}.compare_by_identity
  todo = [root]
  sink = nil
  todo.each do |n|
    sink = n if n.type == :send && n.children[1] == :consume
    n.children.grep(Parser::AST::Node).each { |child| parents[child] = n; todo << child }
  end
  raise unless sink
  c = klass.new(parents, ->(n) { n.type == :send && n.children[1] == :new }).guard(call,sink)
  raise unless %w[::Ticket untyped].include?(c.arguments.first.last)
  c.arguments.first.last == "::Ticket"
end

wrappers = ["if other; BODY; end", "other && (BODY)", "begin; BODY; end", "1.times { BODY }",
            "if other; 1; BODY; end", "[1].each { |i| BODY }", "case other; when Object; BODY; end",
            "begin; BODY; ensure; nil; end"]
edits = ["a << V", "b=a; b << V", "a.push(V)", "other.each { a }"]
inputs = edits.product(["other","Ticket.new","nil"],wrappers)
defs = [:original,:inner,:outer].flat_map do |variant|
  inputs.map do |edit,v,wrap|
    reset = "a.replace([Ticket.new]); "
    prefix = variant == :inner ? reset : ""
    body = (variant == :outer ? reset : "") + wrap.sub("BODY", prefix + "a.each { |x| consume(x) }")
    "a=[Ticket.new]; #{edit.sub('V',v)}; #{body}"
  end
end.each_with_index.map { |body,i| "def run#{i}(other); #{body}; end" }
src = +"class Ticket; end\nclass Relay\n  def consume(x) = x\n"
rbs = +"class Ticket\nend\nclass Relay\n  def consume: (untyped) -> untyped\n"
defs.each_with_index do |d,i|
  src << "#{d}\n"
  rbs << "  def run#{i}: (untyped) -> untyped\n"
end
outside = Object.new
def outside.each(&block)
  @saved = block
  result = block.call(:ok)
  result << self << self
end
replacement = Object.new
def replacement.each
  a = yield :ok
  a.define_singleton_method(:each) { |&read| read.call(:foreign) }
end
# Compare the same generated sends before and after a hypothetical edit.
# A missing send is observable even when both executions raise.
def outside.stamp = :original
def outside.mark = :collision

def outcomes(defs, outside, selector)
  scope = Module.new
  scope.module_eval("class Ticket; def #{selector} = :hit; end\nclass Relay\n" +
    defs.take(96).join("\n") +
    "\nattr_reader :seen\ndef consume(x); (@seen ||= []) << x.#{selector}; end\nend")
  (0...96).map do |i|
    relay = scope::Relay.new
    begin
      relay.public_send("run#{i}",outside)
      relay.seen
    rescue NoMethodError => e
      raise unless e.receiver.nil? && e.name == selector
      [relay.seen,e.name]
    end
  end
end
changes = outcomes(defs,outside,:stamp).zip(outcomes(defs,outside,:mark)).map do |pre,post|
  pre == post ? :same : pre.last == :stamp ? :exception : :collision
end
raise "unexpected observations" unless changes.tally == { same: 24, collision: 48, exception: 24 }
warn changes.tally.inspect

Dir.mktmpdir do |dir|
  File.write("#{dir}/Steepfile", "target :app do\n disable_collection\n signature 'source.rbs'\n check 'sample.rb'\nend\n")
  File.write("#{dir}/sample.rb", src << "end\n")
  File.write("#{dir}/source.rbs", rbs << "end\n")
  scope = Module.new
  scope.module_eval(src)
  relay = scope::Relay.new
  reports = [Sigfactory::Project, Sigfactory::ScarpProject].map do |backend|
    calls = backend.new(dir).calls(["sample.rb"]).select { _1.name == "consume" }.sort_by(&:line)
    raise unless calls.size == defs.size
    calls.each_with_index.map do |call,i|
      raise "misaligned" unless call.line == i+4
      [old,current].map { |k| disposition(k, defs.fetch(i),call) }
    end
  end
  raise "backend mismatch" unless reports.first == reports.last
  puts "import Once\nopen Mutable Mutable.Outer Observer"
  counts = Hash.new(0)
  additions = 0
  flips = 0
  reports.first.each_with_index do |(earlier,now),i|
    values = []
    relay.define_singleton_method(:consume) do |x|
      values << (x.nil? ? ".nilValue" : scope::Ticket === x ? ".token" : ".external")
    end
    relay.public_send("run#{i}",outside)
    src = defs.fetch(i)
    raise "default allow" if SingleEntry.lower(src)
    if (ops = SingleEntry.lower(src,ordinary:true))
      raise "unexpected coverage" if now || !(96...168).cover?(i)
      additions += 1
      plan = "⟨true,true,true,true,#{ops},[.edit false (.replace [.fresh true])]⟩"
      puts "example : Mutable.Once.allow #{plan} = true ∧ Mutable.Once.read #{plan} = [#{values.join(',')}] := by decide +kernel"
      [src.sub("1.times", "2.times").sub("[1].each", "[1,2].each"),
       src.sub("a.replace", "hook; a.replace"), src.sub("Ticket.new", "other"),
       src.sub("a.each", "a << other; a.each")].each do |bad|
        raise "accepted mutation" if SingleEntry.lower(bad,ordinary:true)
      end
    end
    expected = values.uniq == [".token"]
    counts[[i / 96, i % 96 >= 72, [3,5].include?(i%8), earlier, now, expected]] += 1
    if i < 96
      raise "changed despite retention" unless now == (changes.fetch(i) == :same)
      puts "example : agrees #{i} [#{values.join(',')}] #{earlier} = #{earlier == expected} ∧ " \
           "agrees #{i} [#{values.join(',')}] #{now} = true := by decide +kernel"
    else
      recorded = values
      values = []
      relay.public_send("run#{i}",replacement)
      flips += 1 if recorded != values
      raise "unexpected mutation" unless (recorded == values) == (i%96 < 72)
      raise "unsafe retained" if now && recorded != values
      values = recorded
      puts "example : retain (guarded #{i%96}) = #{i%96 < 72} := by decide +kernel"
      puts "example : final (prior #{i%96} ++ [.edit false (.replace [.fresh true])]) = [#{values.join(',')}] ∧ " \
           "retain (prior #{i%96} ++ [.edit false (.replace [.fresh true])]) = #{expected} := by decide +kernel"
    end
  end
  raise "missing addition" unless additions == 18
  raise "missing flips" unless flips == 48
  warn counts.inspect
end
