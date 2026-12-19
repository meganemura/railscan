# frozen_string_literal: true
require "minitest/autorun"
require "parser/current"
require_relative "gateway_axioms"

class GatewayAxiomsTest < Minitest::Test
  def compatible?(code)
    call = Parser::CurrentRuby.parse(code)
    GatewayAxioms.compatible?("::ActionController::Instrumentation",:render,call.children.drop(2))
  end

  def test_local_contradiction
    ['render "inbox", stream: true','render({stream: enabled})',
     'render plain: 0','render html: nil','render body: ["chunk"]',
     'render({**options})'].each { |code| refute compatible?(code), code }
  end

  def test_remaining_assumptions
    assert compatible?('render plain: "ok"')
    assert compatible?('render html: name, stream: false')
  end
end
