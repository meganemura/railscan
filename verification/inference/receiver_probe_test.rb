# frozen_string_literal: true

require "minitest/autorun"
require_relative "receiver_probe"

class ReceiverProbeTest < Minitest::Test
  def test_value_and_receiver
    bodies = {
      direct: "(flag ? Left.new : external).stamp",
      reverse: "(flag ? external : Right.new).stamp",
      chain: "item = flag ? Left.new : external; other = item; other.stamp",
      unsupported: "item = Left.new; item = external if flag; item.stamp",
      local: "item = flag ? Left.new : external; item.stamp",
      single: "Left.new.stamp",
      union: "(flag ? Left.new : Right.new).stamp",
      known: "item = Left.new; item.stamp",
      overwritten: "item = flag ? Left.new : external; item = Left.new; item.stamp"
    }
    source = <<~SRC
      class Left
        def stamp = 1
      end
      class Right
        def stamp = "two"
      end
      class Recorder
        #{bodies.map { |name, body| "def #{name}(flag, external); #{body}; end" }.join("\n  ")}
      end
    SRC
    signature = <<~RBS
      class Left
        def stamp: () -> ::Integer
      end
      class Right
        def stamp: () -> ::String
      end
      class Recorder
        #{bodies.keys.map { |name| "def #{name}: (untyped, untyped) -> untyped" }.join("\n  ")}
      end
    RBS
    [Sigfactory::Project, Sigfactory::ScarpProject].each do |checker|
      rows = Inference::ReceiverProbe.analyze(source, signature, checker)
      observations = rows.select { |k, _| k[2] == "::Recorder" }.transform_keys { _1[3].to_sym }
      [:direct, :reverse, :local, :chain, :unsupported].each { assert_nil observations.fetch(_1).candidate }
      [:single, :known, :overwritten, :union].each { refute_nil observations.fetch(_1).candidate }
      found = observations.transform_values { [_1.body, _1.receiver] }
      assert_equal ["::Integer", "untyped"], found[:direct], found.inspect
      assert_equal ["::String", "untyped"], found[:reverse]
      assert_equal ["::Integer", "untyped"], found[:local]
      [:single, :known, :overwritten].each { assert_equal ["::Integer", "::Left"], found[_1] }
      assert_includes found[:union].last, "::Right"
      assert_includes found[:union].last, "::Left"
    end
  end
end
