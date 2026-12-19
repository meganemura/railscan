# frozen_string_literal: true

# Explicit optional integration probe. Only the synthetic classes below
# are changed. Run in a fresh process outside the application.
require_relative "live_members"
LiveMembers.reader(ARGV.fetch(0))

root = Class.new
source = "def select(value)\n  value\nend"
root.class_eval(source, "synthetic.rb", 1)
row = { "argument" => true, "binder" => "value".bytes, "words" => [".push .argument", ".leave"] }
capture = -> { LoadedExits.capture(root, :select) }
check = lambda do |expected, entry, evidence|
  actual = LiveMembers.compare(root, evidence, entry)
  raise "expected #{expected}, got #{actual}" unless actual == expected
end

entry = capture.call
check.call(:public_match, entry, row)
check.call(:words_changed, entry, row.merge("words" => [".push .yes", ".leave"]))
root.send(:private, :select)
check.call(:invalidated, entry, row)
check.call(:not_public, capture.call, row)
root.send(:public, :select)
entry = capture.call
root.class_eval(source.gsub("value", "other"), "synthetic.rb", 1)
check.call(:invalidated, entry, row)
check.call(:binder_changed, capture.call, row)
root.class_eval(source, "synthetic.rb", 1)
entry = capture.call
object = root.new
def object.select(_value) = nil
check.call(:public_match, entry, row)
raise "expected singleton counterexample" unless object.select(42).nil?
root.prepend(Module.new { def select(_value) = false })
check.call(:invalidated, entry, row)
check.call(:wrong_owner, capture.call, row)
puts "Checked visibility, same-span binder replacement, singleton shadow and prepend"

original = JSON.generate([{ member: "def f: () -> true" }])
begin
  LiveMembers.verified(original.sub("true", "false"), Digest::SHA256.hexdigest(original))
  raise "accepted changed bytes"
rescue RuntimeError => error
  raise unless error.message == "snapshot does not match replay"
end

# Synthetic receivers only. public_method may call respond_to_missing?.
# Compare a bound implementation, including owner, not just code bytes.
def same_dispatch?(receiver, entry)
  return false unless LoadedExits.current?(entry) && entry.visibility == :public
  target = Kernel.instance_method(:public_method).bind_call(receiver, entry.name)
  target.owner.equal?(entry.method.owner) && target == entry.method.bind(receiver) &&
    RubyVM::InstructionSequence.of(target).equal?(entry.code) && LoadedExits.current?(entry)
rescue NameError, TypeError
  false
end

parent = Class.new
parent.class_eval(source, "synthetic.rb", 1)
child = Class.new(parent)
entry = LoadedExits.capture(parent, :select)
receiver = child.new
raise "missed inherited target" unless same_dispatch?(receiver, entry)
def receiver.select = false
raise "ignored wrong arity" if same_dispatch?(receiver, entry)
begin
  receiver.select(42)
  raise "unexpected fallback"
rescue ArgumentError
  # A wrong-arity hit cannot fall through to the parent.
end
child.class_eval(source, "synthetic.rb", 1)
raise "accepted another owner" if same_dispatch?(child.new, entry)
hidden = Class.new(parent) { private :select }
raise "accepted private method" if same_dispatch?(hidden.new, entry)
stopped = Class.new(parent) { undef_method :select }
raise "accepted undefined method" if same_dispatch?(stopped.new, entry)
puts "Checked inherited, singleton arity, same-text override, private and undef dispatch"
