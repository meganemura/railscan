# frozen_string_literal: true

require "test_helper"
require "hegel"

class DirectSendTest < Minitest::Test
  include Hegel::Syntax::Methods
  P = Sigfactory::Parameters

  class Crate
    private

    def pack(item, *rest) = [item, *rest]
  end

  def test_only_the_name_cannot_supply_an_argument
    Hegel.test(test_cases: 32, seed: 19) do |tc|
      n = tc.draw(integers(min_value: 0, max_value: 6))
      values = Array.new(n, 5)
      site = sent.with(arguments: sent.arguments + values.map { ["int", "::Integer"] })
      if n.zero?
        assert_raises(ArgumentError) { Crate.new.send(:pack, *values) }
        assert_equal "::Integer", decision([site]).type
      else
        assert_equal values, Crate.new.send(:pack, *values)
        assert_nil decision([site]).type
      end
    end
  end

  def sent
    P::Call.new(path: "crate.rb", line: 2, name: "send", kind: "untyped", receiver: "lvar",
                receiver_type: "untyped", reached: [], arguments: [["lvar", "untyped"]], keywords: {}, spread: nil)
  end

  def decision(calls, enabled: true, kind: "req", name: "pack")
    target = P::Method.new(owner: "::Crate", name: name, callers: ["::Crate"], open: nil,
                           parameters: [Sigfactory::Facts::Parameter.new(kind: kind, name: "item")])
    direct = sent.with(name: name, kind: "typed", receiver: nil, reached: ["::Crate##{name}"], arguments: [["int", "::Integer"]])
    P.decide([target], [direct, *calls], [], direct_send: enabled).fetch(0)
  end

  def test_other_ways_in_stay_open
    assert_nil decision([sent], enabled: false).type
    assert_nil decision([sent], kind: "opt").type
    assert_nil decision([sent], name: "initialize").type
    assert_equal "::Integer", decision([sent.with(kind: "typed", receiver_type: "::Crate", reached: ["::Kernel#send"])]).type
    [sent.with(name: "method"), sent.with(spread: "a splat"), sent.with(keywords: { "x" => "untyped" }),
     sent.with(kind: "typed", reached: ["::Crate#send"]), sent.with(kind: "error"),
     sent.with(arguments: []), sent.with(arguments: [["forwarded_args", "untyped"]])].each do |other|
      assert_match(/names its method/, decision([sent, other]).reason)
    end
  end

  class Adapter < Crate
    def send(name) = __send__(name, "extra")
  end

  def test_the_premise_is_necessary
    assert_equal ["extra"], Adapter.new.send(:pack)
    assert_nil decision([sent.with(kind: "typed", receiver_type: "::Crate", reached: ["::Adapter#send"])]).type
  end

  def test_withdrawing_direct_dispatch_changes_the_cache_key
    before = ENV["SIGFACTORY_DIRECT_SEND"]
    ENV["SIGFACTORY_DIRECT_SEND"] = "1"
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p(File.join(root, "config"))
      config = File.join(root, "config/sigfactory.rb")
      baseline = Sigfactory::Workspace.new(root).send(:results_key, {}, [])
      [P::CLOSED_WORLD, P::DIRECT_SEND].each do |sentence|
        File.write(config, "Sigfactory.does_not_hold #{sentence.inspect}\n")
        workspace = Sigfactory::Workspace.new(root)
        assert_equal sentence != P::DIRECT_SEND, baseline == workspace.send(:results_key, {}, [])
        assert_nil workspace.instance_variable_get(:@unheld)
      end
    end
  ensure
    ENV["SIGFACTORY_DIRECT_SEND"] = before
  end
end
