# frozen_string_literal: true
require_relative "permit_boot"
require "minitest/autorun"

class PermitBootTest < Minitest::Test
  class Model
    attr_reader :title
    alias heading title
  end
  class Controller
    private
    def allowed = nil
  end

  autoload :Pending, "never_load_this_fixture"

  def test_witness_only
    report = PermitBoot.capture(Model.name,Controller.name,"allowed",%w[heading],__FILE__)
    assert_equal "open",report[:status]
    assert_nil report[:targets]["#{Model.name}#heading="]
    assert_equal :title,report[:targets].fetch("#{Model.name}#heading")[:original]
    assert_equal Controller.name,report[:targets].fetch("#{Controller.name}#allowed")[:owner]
    assert_nil PermitBoot.loaded("PermitBootTest::Pending")
    assert_equal "never_load_this_fixture",PermitBootTest.autoload?(:Pending)
  end
end
