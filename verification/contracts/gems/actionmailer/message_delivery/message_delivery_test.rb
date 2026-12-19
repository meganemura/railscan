# frozen_string_literal: true

# What the message delivery contract writes on a made-up run, and that it
# writes nothing with no message delivery in the signatures, when no
# conformance ran, or when the conformance saw another answer.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "message_delivery"

class MessageDeliveryTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::Parcel\nend\n"
  DELIVERY = "#{BEFORE}class ::ActionMailer::MessageDelivery\nend\n".freeze
  # Made-up evidence, for a run with no lock and no archives.
  SOURCES = { "lib/action_mailer/message_delivery.rb" => { gem: "actionmailer-0.0.0", sha256: "f" * 64 } }.freeze
  SEEN = Contracts::MessageDelivery::SEEN.transform_keys(&:to_sym)

  def test_a_delivery_gets_what_deliver_now_gives
    text, report = written("message_delivery", text: DELIVERY, sources: SOURCES, seen: SEEN)
    assert report[:written]
    assert_includes text, "class ::ActionMailer::MessageDelivery\n  def deliver_now: () -> (::Mail::Message | ::Exception | false | nil)\nend\n"
    assert_equal Contracts::MessageDelivery.assumptions, report[:assumptions]
  end

  def test_no_delivery_leaves_the_signatures_as_they_are
    text, = written("message_delivery", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal BEFORE, text
  end

  def test_no_conformance_leaves_the_signatures_as_they_are
    assert_equal [DELIVERY, { unresolved: "no conformance ran" }], written("message_delivery", text: DELIVERY)
  end

  def test_another_answer_of_the_gems_stops_the_run
    seen = { classes: SEEN[:classes].merge("halted" => "Symbol") }
    assert_raises(RuntimeError) { written("message_delivery", text: DELIVERY, sources: SOURCES, seen:) }
  end
end
