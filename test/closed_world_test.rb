# frozen_string_literal: true

require "test_helper"
require "sigfactory/closed_world"
require "sigfactory/receivers"
require "sigfactory/workspace"

# ClosedWorld is the one entry the typing rules ask whether a method may be
# replaced, so it loads on its own and gives the defs Redefined reads.
class ClosedWorldTest < Minitest::Test
  def test_a_def_another_definition_may_replace_is_named_with_its_reason
    texts = { "lib/box.rb" => "class Box\n  def x = 1\n  define_method(:x) { 2 }\n  def y = 3\nend\n" }

    assert_equal({ ["lib/box.rb", 2] => "define_method at lib/box.rb:3 may replace it" }, Sigfactory::ClosedWorld.replaceable_defs(texts))
  end

  def test_a_plain_project_asks_it_for_the_calls_a_dynamic_definition_may_shadow
    texts = { "lib/box.rb" => "class Box\n  def x = 1\nend\n" }
    hierarchy = Sigfactory::Receivers.hierarchy(parents: {}, modules: Set.new, mixins: {})

    assert_instance_of Sigfactory::PlainShadows, Sigfactory::ClosedWorld.shadowed_calls(texts, hierarchy)
  end

  def test_instance_variable_set_defined_another_way_counts_as_a_redefinition
    own = "class Box\n  def reset = instance_variable_set(:@x, 1)\nend\n"
    ["def instance_variable_set(n, v) = nil", "define_method(:instance_variable_set) { |n, v| }", "alias_method :instance_variable_set, :fwd", "send(:define_method, name) { }"].each do |line|
      texts = { "lib/box.rb" => own, "lib/crate.rb" => "class Crate\n  def fwd(n, v) = nil\n  #{line}\nend\n" }

      assert Sigfactory::ClosedWorld.may_define?(texts, "instance_variable_set"), line
      names, = Sigfactory::Workspace.variable_sets(texts)
      assert_includes names.keys, "@x", line
    end
    refute Sigfactory::ClosedWorld.may_define?({ "lib/box.rb" => own }, "instance_variable_set")
  end

# What a class body mixes in, Reflect reads at boot. A mixin that runs
# later, in a def or a block that is not run at boot, may put any name
# ahead of a library method, and so may a send there that may be a mixer.
def test_a_mixin_that_may_run_after_the_boot_may_answer_ahead_of_a_library_method
  late = ->(body) { Sigfactory::ClosedWorld.late_mixins({ "app/a.rb" => body }) }
  ["class A\n  def hook = self.class.include(Extra)\nend\n",
   "class A\n  def hook(c) = c.prepend(Extra)\nend\n",
   "class A\n  def hook = extend(Extra)\nend\n",
   "class A\n  def hook(m) = self.class.send(:include, m)\nend\n",
   "class A\n  def hook(n, m) = self.class.send(n, m)\nend\n",
   "class A\n  def hook = self.class.method(:include).call(Extra)\nend\n",
   "later { A.include(Extra) }\n",
   "Rails.application.config.to_prepare do\n  queue.later { A.include(Extra) }\nend\n"].each do |body|
    refute_empty late.(body), body
    assert Sigfactory::ClosedWorld.may_answer_ahead?({ "app/a.rb" => body }, "redirect_to"), body
  end
  # A class body runs at boot, so none of its mixins is late, though a
  # prepend of a module the texts do not show may still define the name.
  assert_empty late.("class A\n  prepend(some_module)\nend\n")
  ["class A\n  include Extra\n  extend self\nend\n",
   "Rails.application.config.to_prepare do\n  A.include(Extra)\n  A.class_eval { include Extra }\n  [A, B].each { _1.include(Extra) }\nend\n",
   "module Search\n  def self.[](*cols) = Module.new { extend Concern\n include Extra }\nend\n",
   "class A\n  def show = send(name)\nend\n"].each do |body|
    assert_empty late.(body), body
    refute Sigfactory::ClosedWorld.may_answer_ahead?({ "app/a.rb" => body }, "redirect_to"), body
  end
  assert Sigfactory::ClosedWorld.may_answer_ahead?({ "app/a.rb" => "class A\n  def redirect_to(*) = nil\nend\n" }, "redirect_to")
end

# In a spec file, a group block is the body of a new example group class
# and an example or hook block runs on an example, so a mixer with no
# receiver there mixes into no class of the app: it is the group's own
# mixin or RSpec's include matcher. A mixer handed only literals that
# are never modules mixes in nothing. A receiver, or a file outside the
# specs, still counts.
def test_rspec_blocks_and_literal_arguments_mix_into_no_class_of_the_app
  late = ->(path, body) { Sigfactory::ClosedWorld.late_mixins({ path => body }) }
  spec = "RSpec.describe Story do\n  include ActiveJob::TestHelper\n  context \"x\" do\n    it { expect(list).to include(story) }\n    before { [1].each { include(helper) } }\n  end\nend\n"
  assert_empty late.("spec/models/story_spec.rb", spec)
  refute_empty late.("app/models/story.rb", spec)
  refute_empty late.("spec/models/story_spec.rb", "RSpec.describe Story do\n  it { Story.include(Extra) }\nend\n")
  assert_empty late.("app/a.rb", "class A\n  def hook = include(\"text\", :sym, [1])\nend\n")
  refute_empty late.("app/a.rb", "class A\n  def hook(m) = include(\"text\", m)\nend\n")
end

  def test_the_rules_read_one_list_of_each_kind_of_runner
    assert_same Sigfactory::ClosedWorld::SENDS, Sigfactory::Redefined::SENDS
    assert_same Sigfactory::ClosedWorld::SENDS, Sigfactory::PlainShadows::SENDS
    assert_same Sigfactory::ClosedWorld::METHOD_OBJECTS, Sigfactory::PlainShadows::REFLECTS
    assert_includes Sigfactory::ClosedWorld::METHOD_OBJECTS, :public_instance_method
  end

  # Each method-object call raises without the name it holds, so a call
  # with no argument hands out no callable (ClosedWorld.method_object?).
  def test_a_method_object_call_with_no_argument_raises
    refute Sigfactory::ClosedWorld.method_object?([])
    Sigfactory::ClosedWorld::METHOD_OBJECTS.each do |name|
      [Module.new, Class.new, Object.new].each do |object|
        next unless object.respond_to?(name, true)

        assert_raises(ArgumentError, "#{name} on #{object.class}") { object.__send__(name) }
      end
    end
  end

  # A reader named method on another object, called with no argument,
  # makes no call an alias of a definer.
  def test_a_reader_named_method_leaves_the_other_defs_closed
    texts = { "lib/box.rb" => "class Box\n  def title = \"t\"\n  def verb(request) = request.method\n  alias_method :label, :title\nend\n" }
    assert_empty Sigfactory::ClosedWorld.replaceable_defs(texts)
    texts = { "lib/box.rb" => "class Box\n  def title = \"t\"\n  def verb(request, name) = request.method(name)\n  alias_method :label, :title\nend\n" }
    refute_empty Sigfactory::ClosedWorld.replaceable_defs(texts)
  end

  # Behind SIGFACTORY_CORE_ITERATOR_BLOCKS, a block that a literal's own
  # core iterator yields to writes on the caller's self; any other block
  # may run with another self.
  def test_a_core_iterator_block_on_a_literal_writes_on_self
    box = ->(body) { "class Box\n  def run\n    #{body}\n  end\nend\n" }
    sets = lambda do |texts, on|
      ENV["SIGFACTORY_CORE_ITERATOR_BLOCKS"] = "1" if on
      Sigfactory::Workspace.variable_sets(texts).first.keys
    ensure
      ENV.delete("SIGFACTORY_CORE_ITERATOR_BLOCKS")
    end
    ["[1, 2].each { |n| @x = n }", "(1..3).each { @x = 1 }", "3.times { @x = 1 }", "{a: 1}.each_pair { @x = 1 }"].each do |body|
      refute_includes sets.({ "lib/box.rb" => box.(body) }, true), "@x", body
      assert_includes sets.({ "lib/box.rb" => box.(body) }, false), "@x", body
    end
    {
      "a receiver that is no literal" => { "lib/box.rb" => box.("list.each { @x = 1 }") },
      "an iterator of Enumerable" => { "lib/box.rb" => box.("[1].each_slice(1) { @x = 1 }") },
      "instance_exec on a literal" => { "lib/box.rb" => box.("[1].instance_exec { @x = 1 }") },
      "a block inside the block" => { "lib/box.rb" => box.("[1].each { run_later { @x = 1 } }") },
      "a def of the iterator" => { "lib/box.rb" => box.("[1].each { @x = 1 }"), "lib/array.rb" => "class Array\n  def each = nil\nend\n" },
      "a prepend on the class" => { "lib/box.rb" => box.("[1].each { @x = 1 }"), "lib/m.rb" => "module M\n  def each = nil\nend\nArray.prepend(M)\n" },
      "a prepend on a receiver the text does not settle" => { "lib/box.rb" => box.("[1].each { @x = 1 }"), "lib/m.rb" => "hook { |k| k.prepend(Other) }\n" },
      "a definer of any name" => { "lib/box.rb" => box.("[1].each { @x = 1 }"), "lib/m.rb" => "def make(k, n) = k.define_method(n) { }\n" },
      "a refinement of the class" => { "lib/box.rb" => box.("[1].each { @x = 1 }"), "lib/r.rb" => "module R\n  refine Array do\n    def each = nil\n  end\nend\n" },
      "a refinement the texts do not show" => { "lib/box.rb" => "using Lib::Ext\n" + box.("[1].each { @x = 1 }") }
    }.each do |label, texts|
      assert_includes sets.(texts, true), "@x", label
    end
  end
end
