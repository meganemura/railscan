# frozen_string_literal: true

require "digest"
require "sigfactory"
require "scarp"
require "sigfactory/scarp_project"
require "tmpdir"

peer = File.expand_path(ARGV.fetch(0))
raise "wrong peer" unless %w[
  7730b9b6e71a47528db831310a001a16a71ab31678d4d72e799e64f5217d9fd6
  8ef4d32647964c0807731d0c4c27f6b18aab214f227649ac356d4714d7fc3eac
].include?(Digest::SHA256.file(peer).hexdigest)
require peer

# Observe the selected receiver at block entry. Do not change the verdict.
module Capture
  attr_reader :records
  def unsafe_iteration?(arrays, block, name, formal)
    if (b = arrays[name])
      ranges = b.instance_variable_get(:@ranges).map { |lo,hi| "(#{lo},#{hi})" }
      (@records ||= []) << "⟨#{b.floor},[#{ranges.join(',')}],#{b.exact?},#{b.instance_variable_get(:@unknown)}⟩"
    end
    super
  end
end
module DirectCapture
  READ = Object.instance_method(:instance_variable_get)
  EACH = Array.instance_method(:each)
  attr_reader :records
  def unsafe_iteration?(arrays, block, name, formal)
    if (b = arrays[name])
      ranges = []
      EACH.bind_call(READ.bind_call(b,:@ranges)) do |pair|
        ranges << "(#{pair[0]},#{pair[1]})"
      end
      (@records ||= []) << "⟨#{READ.bind_call(b,:@floor)},[#{ranges.join(',')}],#{READ.bind_call(b,:@exact)},#{READ.bind_call(b,:@unknown)}⟩"
    end
    super
  end
end

# Previously used observer, new observer and completely unmodified class.
Legacy = Class.new(Sigfactory::ReceiverPaths) { prepend Capture }
Direct = Class.new(Sigfactory::ReceiverPaths) { prepend DirectCapture }

# Controlled counterexample. Install the getter only on the probe's own
# receiver immediately before the observer would read it.
module Trap
  def unsafe_iteration?(arrays, block, name, formal)
    if (b = arrays[name])
      b.define_singleton_method(:floor) { @unknown = true; @floor }
    end
    super
  end
end

Trapped = [Sigfactory::ReceiverPaths,Legacy,Direct].map { |k| Class.new(k) { prepend Trap } }


def check_call(src, call, klass)
  root = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("probe.rb", 1, source: src))
  parents = {}.compare_by_identity
  todo = [root]
  sink = nil
  todo.each do |node|
    sink = node if node.type == :send && node.children[1].to_s == call.name
    node.children.grep(Parser::AST::Node).each { |child| parents[child] = node; todo << child }
  end
  raise "no site" unless sink
  guard = klass.new(parents, ->(n) { n.type == :send && n.children[1] == :new })
  checked = guard.guard(call, sink)
  [checked, guard.respond_to?(:records) ? guard.records : nil]
end

cases = [

  "a.insert(1, other, ParcelTicket.new); a[1,1]=[]",
  "b=a.tap { |a| a << other }; b.pop",
  "a[4]=ParcelTicket.new; a[1,3]=[]",
  "b=a; a.each { |x| b=[ParcelTicket.new]; b << other if b.length == 1 }",
  "b=[a]; b.first << other; b.first.pop"
]
cases << cases.last.sub("pop", "pop(0)")
defs = cases.each_with_index.map do |code,i|
  "def run#{i}(other); a=[ParcelTicket.new]; #{code}; a.each { |x| consume_#{i}(x) }; end"
end
src = +"class ParcelTicket; def stamp = 1; end\nclass ParcelRelay\n"
sig = +"class ParcelTicket\n  def stamp: () -> Integer\nend\nclass ParcelRelay\n"
defs.each_with_index do |definition,i|
  src << "  #{definition}\n  private def consume_#{i}(item) = item.stamp\n"
  sig << "  def run#{i}: (untyped) -> untyped\n  def consume_#{i}: (untyped) -> untyped\n"
end
Dir.mktmpdir do |dir|
  File.write("#{dir}/Steepfile", "target :app do\n disable_collection\n signature 'source.rbs'\n check 'sample.rb'\nend\n")
  File.write("#{dir}/sample.rb", src << "end\n")
  File.write("#{dir}/source.rbs", sig << "end\n")
  reports = [Sigfactory::Project, Sigfactory::ScarpProject].map do |backend|
    calls = backend.new(dir).calls(["sample.rb"]).select { _1.name.start_with?("consume_") }.sort_by(&:line)
    raise unless calls.size == defs.size
    changed = 0
    rows = calls.each_with_index.map do |call,i|
      run = lambda { |klass| check_call(defs.fetch(i), Marshal.load(Marshal.dump(call)), klass) }
      plain, old, direct = [Sigfactory::ReceiverPaths, Legacy, Direct].map(&run)
      raise "observation interference" unless plain.first == direct.first && old == direct
      base, risky, stable = Trapped.map(&run)
      raise "probe interference" unless base.first == stable.first
      changed += 1 if risky.first != base.first
      [call.arguments.first.last, direct.first.arguments.first.last, direct.last]
    end
    warn "#{backend} full call equality #{rows.size}, getter trap differences #{changed}"
    raise "ineffective counterexample" unless changed.positive?
    rows
  end
  raise "disagreement" unless reports.first == reports.last
  warn reports.first.inspect
  scope = Module.new
  scope.module_eval(src)
  relay = scope::ParcelRelay.new
  records = reports.first.each_with_index.map do |(initial, checked, snapshots), i|
    raise "ambiguous evidence" unless snapshots&.one? && initial == "::ParcelTicket"
    raise "unexpected type" unless ["::ParcelTicket","untyped"].include?(checked)
    observed = []
    relay.define_singleton_method("consume_#{i}") do |item|
      observed << (item.instance_of?(scope::ParcelTicket) ? ".token" : ".external")
    end
    relay.public_send("run#{i}", :outside)
    "⟨[#{observed.join(',')}],#{snapshots.first},#{checked == '::ParcelTicket'}⟩"
  end
  puts "import Repair\nopen Mutable.Interval Mutable.Interval.Repair"
  puts "def positive : List Row := [#{records.first(5).join(',')}]"
  puts "def negative : List Row := [#{(records.first(4) + [records.last]).join(',')}]"
  puts "example : permit (paths false) positive = true := by decide +kernel"
  puts "example : validates (paths true) negative = true := by decide +kernel"
  puts "example : permit (paths true) negative = false := by decide +kernel"
  puts "example : permit (paths true) positive = false := by decide +kernel"
  puts "example : permit (paths false) positive.tail = false := by decide +kernel"
end
