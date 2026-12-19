# frozen_string_literal: true

require "sigfactory"
require_relative "admissible_frames"
require "minitest/autorun"

class AdmissibleFramesTest < Minitest::Test
  def evidence(step, payload: "payload&.stamp", external: "nil", contract: nil)
    source = <<~SRC
      class Relay
        def start(flag, other)
          if flag
            carry(#{external}, false)
          else
            carry(Ticket.new, true)
          end
        end
        private
        def visit(item)
          #{step}
        end
        def carry(payload, again)
          visit(payload) if again
          #{payload}
        end
      end
    SRC
    tree = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("a.rb", 1, source: source))
    permitted = Set["nil", "::Ticket"]
    checker = AdmissibleFrames.new(tree, constructor: :Ticket, observer: :stamp)
    checker.validate(contract || { "carry" => permitted, "visit" => permitted })
  end

  def test_contract_does_not_invent_a_reachable_nil
    proof = evidence("carry(item, false)")
    assert_equal Set["::Ticket"], proof.reachable["visit"]
    assert_equal Set["nil", "::Ticket"], proof.permitted["visit"]
    assert_equal proof.permitted["carry"], proof.reachable["carry"]
  end

  def test_extra_input_must_be_safe_in_the_body
    assert_nil evidence("item.stamp; carry(item, false)")
    assert evidence("item&.stamp; carry(item, false)")
    assert_nil evidence("carry(item, true)")
    assert_nil evidence("carry(item, false)", payload: "payload.stamp")
    assert_nil evidence("carry(item, false)", external: "other")
    assert_nil evidence("carry(item, false)", external: "false")
    assert_nil evidence("carry(item, false)", contract: { "carry" => Set["nil", "::Ticket"] })
  end
end
