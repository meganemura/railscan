# frozen_string_literal: true

require "minitest/autorun"
require_relative "writer_result"

class FrameCounterexampleTest < Minitest::Test
  class Receiver
    alias capture binding

    def initialize
      @values = {}
    end

    def exposed(value)
      capture.local_variable_set(:value, false)
      @values[0] = value
    end

    def direct(value)
      @values[0] = value
    end
  end

  def verify(name)
    node = Prism.parse_file(__FILE__).value.breadth_first_search do |item|
      item.is_a?(Prism::DefNode) && item.name == name
    end
    frame = RubyVM::InstructionSequence.of(Receiver.instance_method(name)).to_a
    assert_equal [:argument, 0], Inference::WriterResult.projection(node, frame)
    Inference::WriterResult.quiet_prefix?(frame)
  end

  def test_alias_of_binding
    refute verify(:exposed)
    assert_equal false, Receiver.new.exposed("input")
  end

  def test_instrumentation_can_change_even_a_quiet_prefix
    assert verify(:direct)
    receiver = Receiver.new
    trace = TracePoint.new(:call) do |event|
      if event.defined_class == Receiver && event.method_id == :direct
        event.binding.local_variable_set(:value, false)
      end
    end
    assert_equal "input", receiver.direct("input")
    assert_equal false, trace.enable { receiver.direct("input") }
    assert_equal "input", receiver.direct("input")
  end
end
