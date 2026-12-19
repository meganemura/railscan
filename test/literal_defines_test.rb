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
end
