# frozen_string_literal: true

require "test_helper"
require "sigfactory/writer_calls"

# A call of Ruby's own writer stores its argument. The checker reports no
# `@name =` for that call, so the variable is counted only where every
# store is one of those calls. The classes here are invented.
class WriterCallStoresTest < Minitest::Test
  W = Sigfactory::WriterCalls
  PATH = "lib/parcel.rb"

  def call(name = "label=", type: "::String", receiver_type: "::Parcel", line: 5, kind: "typed", receiver: "lvar", spread: nil, arguments: nil)
    Sigfactory::Parameters::Call.new(
      path: PATH, line: line, name: name, kind: kind, receiver: receiver, receiver_type: receiver_type,
      reached: ["::Parcel##{name}"], arguments: arguments || [["str", type]], keywords: {}, spread: spread
    )
  end

  def decide(text, calls, writers = [["::Parcel", "@label"]])
    W.decide({ PATH => text }, calls, writers)
  end

  PLAIN = <<~RUBY
    class Parcel
      attr_accessor :label

      def ship(parcel)
        parcel.label = "west"
      end
    end
  RUBY

  def test_a_plain_writer_call_is_the_write_of_the_variable
    writes, counted = decide(PLAIN, [call])
    assert_equal [["::Parcel", "@label"]], counted
    assert_equal [["::Parcel", "@label", "::String", "ship"]], writes.map { [_1.owner, _1.name, _1.type, _1.within] }
  end

  def test_a_writer_no_call_reaches_is_not_counted
    writes, counted = decide(PLAIN, [])
    assert_empty writes
    assert_empty counted
  end

  def test_a_replaced_writer_is_not_counted
    text = PLAIN.sub("end\n", "  def label=(value) = value\nend\n")
    writes, counted = decide(text, [call])
    assert_empty writes
    assert_empty counted
  end

  def test_a_send_that_passes_a_value_is_not_counted
    text = PLAIN.sub("parcel.label = \"west\"", "parcel.send(:label=, \"west\")")
    _writes, counted = decide(text, [call])
    assert_empty counted
  end

  def test_an_operator_write_is_not_counted
    text = PLAIN.sub("parcel.label = \"west\"", "parcel.label += \"west\"")
    _writes, counted = decide(text, [call])
    assert_empty counted
  end

  def test_an_untyped_receiver_is_not_counted
    _writes, counted = decide(PLAIN, [call(receiver_type: "untyped")])
    assert_empty counted
  end

  def test_a_call_on_another_class_does_not_count_this_writer
    _writes, counted = decide(PLAIN, [call(receiver_type: "::Crate")])
    assert_empty counted
  end

  def test_a_computed_send_that_passes_a_value_opens_every_writer
    text = PLAIN.sub("parcel.label = \"west\"", "parcel.send(name, \"west\")")
    _writes, counted = decide(text, [call])
    assert_empty counted
  end

  def test_a_call_on_self_writes_the_class_the_call_is_written_in
    text = PLAIN.sub("parcel.label = \"west\"", "self.label = \"west\"")
    writes, counted = decide(text, [call(receiver: "self", receiver_type: "self")])
    assert_equal [["::Parcel", "@label"]], counted
    assert_equal ["::String"], writes.map(&:type)
  end

  def test_a_send_of_one_argument_does_not_open_the_writer
    text = PLAIN.sub("end\n", "  def show(parcel) = parcel.send(:label)\nend\n")
    _writes, counted = decide(text, [call])
    assert_equal [["::Parcel", "@label"]], counted
  end
end
