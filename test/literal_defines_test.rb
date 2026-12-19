# frozen_string_literal: true

# Ruby's attribute writer returns the value it stored. The research
# switch types that result only where the text names the writer, and
# leaves every other shape as it was.
require "test_helper"
require "tmpdir"
require "hegel"

class LiteralDefinesTest < Minitest::Test
  include Hegel::Syntax::Methods

  def setup
    super
    @previous = ENV["SIGFACTORY_LITERAL_DEFINES"]
  end

  def teardown
    ENV["SIGFACTORY_LITERAL_DEFINES"] = @previous
    super
  end

  def test_the_writer_returns_the_assigned_value
    Hegel.test(test_cases: 30, seed: 1919) do |tc|
      field = tc.draw(sampled_from(%i[parcel note item]))
      mode = tc.draw(sampled_from(%i[attr_writer attr_accessor]))
      klass = Class.new
      klass.send(mode, field)
      object = klass.new
      [nil, false, 0, "s", Object.new].each do |value|
        got = object.public_send(:"#{field}=", value)
        value.nil? ? assert_nil(got) : assert_same(value, got)
      end
    end
  end

  def test_a_literal_writer_is_typed_only_when_the_switch_is_on
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.types_from_bodies = true\n", mode: "a")
      File.open(File.join(dir, "app/models/order.rb"), "a") do |file|
        file.puts <<~RUBY

          class Order
            attr_accessor :parcel
          end
        RUBY
      end
      results = [nil, "1", nil].map do |flag|
        ENV["SIGFACTORY_LITERAL_DEFINES"] = flag
        status, out, err = Shop.sigfactory(dir, "rbs")
        assert_equal 0, status, [out, err].join
        text = File.read(File.join(dir, "sig/sigfactory/order.rbs"))
        decisions = JSON.parse(File.read(File.join(dir, ".sigfactory/results.json")))
        writer = decisions.fetch("methods").find { _1["owner"] == "::Order" && _1["name"] == "parcel=" }
        [text, writer]
      end
      off_text, off = results[0]
      on_text, on = results[1]
      again_text, again = results[2]
      refute_includes off_text, "def parcel=: [Value]"
      assert_nil off["type"]
      assert_includes off["reason"], "the checker read no def of it"
      assert_includes on_text, "def parcel=: [Value] (Value)"
      assert_includes on_text, "-> Value"
      assert_equal "Value", on["type"]
      assert_equal [off_text, off], [again_text, again]
    end
  end

  def test_a_computed_name_an_override_and_method_missing_stay_untyped
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.types_from_bodies = true\n", mode: "a")
      File.write(File.join(dir, "app/models/parcel_box.rb"), <<~APP)
        class ParcelBox
          field = :parcel
          attr_writer field

          attr_accessor :note
          def note=(value)
            @note = value
            nil
          end

          attr_accessor :stamp
          def method_missing(...)
            super
          end
        end
      APP
      ENV["SIGFACTORY_LITERAL_DEFINES"] = "1"
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, [out, err].join
      text = File.read(File.join(dir, "sig/sigfactory/parcel_box.rbs"))
      refute_includes text, "[Value]"
      decisions = JSON.parse(File.read(File.join(dir, ".sigfactory/results.json"))).fetch("methods")
      %w[parcel= stamp=].each do |name|
        row = decisions.find { _1["owner"] == "::ParcelBox" && _1["name"] == name }
        assert row, name
        assert_nil row["type"], row
      end
      note = decisions.find { _1["owner"] == "::ParcelBox" && _1["name"] == "note=" }
      assert_equal "nil", note["type"]
    end
  end

  def test_a_replacement_the_text_can_still_run_stays_untyped
    Shop.require!(self)
    probes = [
      [<<~ORDER, nil],
        class Order
          attr_accessor :parcel
          name = :parcel=
          define_method(name) { |_value| nil } if ENV["PROBE_REPLACE"]
        end
      ORDER
      [<<~ORDER, <<~TEST]
        class Order
          attr_accessor :parcel
        end
      ORDER
        name = :parcel=
        Order.define_method(name) { |_value| nil } if ENV["PROBE_REPLACE"]
      TEST
    ]
    probes.each do |order, test|
      Dir.mktmpdir do |dir|
        Shop.copy(dir, database: true)
        File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.types_from_bodies = true\n", mode: "a")
        File.open(File.join(dir, "app/models/order.rb"), "a") do |file|
          file.puts
          file.puts order
        end
        File.write(File.join(dir, "test/models/order_replace_test.rb"), test) if test
        ENV["SIGFACTORY_LITERAL_DEFINES"] = "1"
        status, out, err = Shop.sigfactory(dir, "rbs")
        assert_equal 0, status, [out, err].join
        facts = JSON.parse(File.read(File.join(dir, ".sigfactory/facts.json")))
        method = facts.fetch("namespaces").find { _1["name"] == "Order" }.fetch("defined_methods").find { _1["name"] == "parcel=" }
        assert method["attribute_writer"], method
        writer = JSON.parse(File.read(File.join(dir, ".sigfactory/results.json"))).fetch("methods").find { _1["owner"] == "::Order" && _1["name"] == "parcel=" }
        assert_nil writer["type"], writer
        refute_includes File.read(File.join(dir, "sig/sigfactory/order.rbs")), "def parcel=: [Value]"
      end
    end
  end

  def test_replacements_the_text_does_not_settle_stay_untyped
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.types_from_bodies = true\n", mode: "a")
      File.open(File.join(dir, "app/models/order.rb"), "a") do |file|
        file.puts <<~RUBY

          class Order
            attr_accessor :parcel
          end
        RUBY
      end
      {
        "held_box.rb" => <<~RUBY,
          class HeldBox
            attr_accessor :parcel
          end
        RUBY
        "computed_box.rb" => <<~RUBY,
          class ComputedBox
            field = :parcel
            attr_writer field
          end
        RUBY
        "override_box.rb" => <<~RUBY,
          class OverrideBox
            attr_accessor :parcel
            def parcel=(value)
              @parcel = value
              nil
            end
          end
        RUBY
        "missing_box.rb" => <<~RUBY,
          class MissingBox
            attr_accessor :parcel
            def method_missing(...)
              super
            end
          end
        RUBY
        "literal_box.rb" => <<~RUBY,
          class LiteralBox
            attr_accessor :parcel
            define_method(:parcel=) { |_value| nil }
          end
        RUBY
        "string_box.rb" => <<~RUBY,
          class StringBox
            attr_accessor :parcel
            define_method("parcel=") { |_value| nil }
          end
        RUBY
        "loaded_box.rb" => <<~RUBY,
          class LoadedBox
            attr_accessor :parcel
            name = :parcel=
            define_method(name) { |_value| nil }
          end
        RUBY
        "sent_box.rb" => <<~RUBY,
          class SentBox
            attr_accessor :parcel
            send(:define_method, :parcel=) { |_value| nil }
          end
        RUBY
        "parent_box.rb" => <<~RUBY,
          class ParentBox
            attr_accessor :parcel
          end

          class ChildBox < ParentBox
            def parcel=(value)
              @parcel = value
              nil
            end
          end
        RUBY
        "stamp_box.rb" => <<~RUBY,
          module Stamp
            def parcel=(value)
              nil
            end
          end

          class StampBox
            prepend Stamp
            attr_accessor :parcel
          end
        RUBY
        "alias_box.rb" => <<~RUBY,
          class AliasBox
            attr_accessor :parcel
            alias copy= parcel=
          end
        RUBY
        "public_box.rb" => <<~RUBY,
          class PublicBox
            attr_accessor :parcel
            public_send(:define_method, :parcel=) { |_value| nil }
          end
        RUBY
        "singleton_box.rb" => <<~RUBY
          class SingletonBox
            attr_accessor :parcel
            name = :parcel=
            define_singleton_method(name) { |_value| nil } if ENV["PROBE_REPLACE"]
          end
        RUBY
      }.each { |name, text| File.write(File.join(dir, "app/models", name), text) }
      File.write(File.join(dir, "app/models/test_missing_box.rb"), <<~RUBY)
        class TestMissingBox
          attr_accessor :parcel
        end
      RUBY
      File.write(File.join(dir, "test/models/test_missing_box_test.rb"), <<~RUBY)
        class TestMissingBox
          def method_missing(...)
            super
          end
        end
      RUBY
      ENV["SIGFACTORY_LITERAL_DEFINES"] = "1"
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, [out, err].join
      decisions = JSON.parse(File.read(File.join(dir, ".sigfactory/results.json"))).fetch("methods")
      held = decisions.find { _1["owner"] == "::Order" && _1["name"] == "parcel=" }
      assert_equal "Value", held["type"], held
      %w[ComputedBox OverrideBox MissingBox LiteralBox StringBox LoadedBox SentBox ParentBox ChildBox StampBox AliasBox PublicBox SingletonBox TestMissingBox HeldBox].each do |owner|
        next if owner == "HeldBox"

        row = decisions.find { _1["owner"] == "::#{owner}" && _1["name"] == "parcel=" }
        assert row, owner
        refute_equal "Value", row["type"], row
      end
      kept = decisions.find { _1["owner"] == "::HeldBox" && _1["name"] == "parcel=" }
      assert_equal "Value", kept["type"], kept
    end
  end

  def test_a_subclass_mixin_or_define_method_missing_leaves_the_writer_untyped
    Shop.require!(self)
    probes = [
      [<<~ORDER, { "app/models/probe_gift.rb" => <<~RUBY }],
        class Order
          attr_accessor :parcel
        end
      ORDER
        class ProbeGift < Order
          name = :parcel=
          define_method(name) { |_value| nil } if ENV["PROBE_REPLACE"]
        end
      RUBY
      [<<~ORDER, { "app/models/probe_wrap.rb" => <<~RUBY }],
        class Order
          attr_accessor :parcel
          include ProbeWrap if ENV["PROBE_REPLACE"]
        end
      ORDER
        module ProbeWrap
          def parcel=(value)
            nil
          end
        end
      RUBY
      [<<~ORDER, {}]
        class Order
          attr_accessor :parcel
          define_method(:method_missing) { |*| super }
        end
      ORDER
    ]
    probes.each do |order, extra|
      Dir.mktmpdir do |dir|
        Shop.copy(dir, database: true)
        File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.types_from_bodies = true\n", mode: "a")
        File.open(File.join(dir, "app/models/order.rb"), "a") do |file|
          file.puts
          file.puts order
        end
        extra.each { |path, text| File.write(File.join(dir, path), text) }
        ENV["SIGFACTORY_LITERAL_DEFINES"] = "1"
        status, out, err = Shop.sigfactory(dir, "rbs")
        assert_equal 0, status, [out, err].join
        writer = JSON.parse(File.read(File.join(dir, ".sigfactory/results.json"))).fetch("methods").find { _1["owner"] == "::Order" && _1["name"] == "parcel=" }
        refute_equal "Value", writer["type"], writer
        refute_includes File.read(File.join(dir, "sig/sigfactory/order.rbs")), "def parcel=: [Value]"
      end
    end
  end
end
