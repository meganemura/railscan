# frozen_string_literal: true

# Lean holds what the conformance saw to the model of deliver_now: each
# ending gives a Mail::Message, the handled error, false, or nil. Each
# change below takes one away, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "message_delivery"

class MessageDeliveryCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def report(**changed)
    { "observations" => { "classes" => Contracts::MessageDelivery::CLASSES.merge(changed.transform_keys(&:to_s)) } }
  end

  def test_lean_holds_the_classes_to_the_model_and_each_change_is_refused
    assert_certificate(
      "a handler's own value" => { rescued: "Symbol" },
      "a delivery that gives another class" => { mailed: "String" }
    ) { |**changed| certified("message_delivery", report: report(**changed), signatures: "") }
  end

  def test_a_row_the_conformance_did_not_hand_over_stops_the_writer
    classes = Contracts::MessageDelivery::CLASSES.except("silent")
    assert_raises(KeyError) { certified("message_delivery", report: { "observations" => { "classes" => classes } }, signatures: "") }
  end
end
