# frozen_string_literal: true

# Cross-check the 1522 426818a6 family. Heap ids are derived from the
# generated binding operations, independently of observed results.
class Ticket
  def stamp = 1
  def mark = 1
end

class Relay
  attr_reader :items
  def initialize = @items = []
  def consume(x) = @items << x
end

def bind_id(ids, op, fresh)
  dst, src = op.split(" = ")
  ids[dst] = src == "[Ticket.new]" ? fresh : ids.fetch(src) if dst
end

other = Object.new
def other.stamp = :outside
def other.mark = :collision

assign = ["", "b = a", "a = b", "a = [Ticket.new]", "b = [Ticket.new]"]
edits = ["", "a << other", "b << other", "b << Ticket.new"]
def command(op)
  return if op.empty?
  dst, kind, src = op.split
  return ".alloc #{dst == 'b'} [.token]" if src == "[Ticket.new]"
  return ".copy #{dst == 'b'} #{src == 'b'}" if kind == "="
  ".push #{dst == 'b'} .#{src == 'other' ? 'external' : 'token'}"
end

raw = []
cases = {}
counts = Hash.new(0)
assign.product(edits, assign, %w[a b], ["", "a", "b"]).each do |first, edit, second, from, during|
  ids = { "a" => 0, "b" => 1 }
  bind_id(ids, first, 2)
  dst, arg = edit.split(" << ")
  before = dst ? "(some ⟨#{ids.fetch(dst)}, .#{arg == 'other' ? 'external' : 'token'}, none⟩)" : "none"
  bind_id(ids, second, 3)
  body = if during.empty?
           "[]"
         else
           id = ids.fetch(during)
           "[⟨#{id}, .external, some (#{id},1)⟩]"
         end
  term = "prepare #{ids.fetch(from)} #{before} #{body}"
  tail = during.empty? ? "" : "; #{during} << other if #{during}.length == 1"
  # Only fixed generator strings can reach class_eval.
  Relay.class_eval("def run(other); a = [Ticket.new]; b = [Ticket.new]; #{first}; #{edit}; #{second}; " \
                   "#{from}.each { |x| consume(x)#{tail} }; end")
  receiver = Relay.new
  receiver.run(other)
  items = receiver.items
  local = items.all? { _1.instance_of?(Ticket) }
  raise "unexpected collision" unless (items.map(&:stamp) == items.map(&:mark)) == local
  raise "alias abstraction lost a distinction" if cases.key?(term) && cases[term] != local
  commands = [first, edit, second].filter_map { command(_1) }.join(", ")
  loop_body = during.empty? ? "[]" : "[⟨#{during == 'b'}, .external, some (#{during == 'b'},1)⟩]"
  setup = "setup [.token] [.token] [#{commands}]"
  raw << "example : approve (#{setup}) #{from == 'b'} #{loop_body} = #{local} := by decide +kernel"
  counts[local] += 1
  cases[term] = local
end
raise counts.inspect unless counts == { true => 274, false => 326 }
puts "import Setup", "open Yield Yield.Setup", *raw
cases.each { |term, expect| puts "example : #{term} = #{expect} := by decide +kernel" }
warn "yield: #{counts}, #{cases.size} distinct certificates"
