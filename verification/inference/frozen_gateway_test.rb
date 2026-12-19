# frozen_string_literal: true
require "minitest/autorun"
require_relative "frozen_paths"

class FrozenGatewayTest < Minitest::Test
  CODE = <<~'APP'
    class Limit
      def initialize(end:, opt: nil)
        @slots = {}
        @slots[:last] = binding.local_variable_get(:end)
        @slots[:detail] = opt if opt
        @slots.freeze
      end
      attr_reader :slots
      def tail = slots.fetch(:last)
      def detail = slots.fetch(:detail)
    end
  APP

  def test_missing_is_not_a_nil_result
    r = FrozenGateway.relation(CODE)
    assert_equal({tail: :end, detail: :opt}, r.fetch(:getters))
    rbs = FrozenGateway.emit(r,storage: :partial)
    assert_includes rbs, "@slots: { ?last: Value0, ?detail: Value1 }"
    assert_includes rbs, "def slots: () -> { last: Value0, ?detail: Value1 }"
    scope = Module.new
    scope.module_eval(CODE)
    value = Object.new
    assert_same value, scope::Limit.new(end: value).tail
    assert_nil scope::Limit.new(end: nil).tail
    assert_equal false, scope::Limit.new(end: false).tail
    [nil,false].each { |opt| assert_raises(KeyError) { scope::Limit.new(end: 1,opt:).detail } }
    assert_same value, scope::Limit.new(end: 1,opt: value).detail
  end

  def test_withdraw
    [
      CODE + "class Limit; def tail = nil; end",
      CODE.sub("def tail", "def binding = slots.fetch(:last)\n  def tail"),
      CODE.sub("@slots.freeze","@slots.clear"),
      CODE.sub("opt if opt","opt if enabled"),
      CODE.sub("fetch(:last)","fetch(:last, nil)"),
      CODE.sub("get(:end)","get(:other)"),
      CODE.sub("attr_reader","attr_accessor"),
      CODE.sub("= opt if opt","= other if opt"),
      CODE.sub("def tail","def replace = @slots = {}\n  def tail")
    ].each { assert_nil FrozenGateway.relation(_1) }
  end
end

class FrozenPathsTest < Minitest::Test
  def test_propagation
    client = <<~'APP'
      class Client
        def a = via.detail
        def b = via.tail
        def via = build
        def build = Limit.new(end: false, opt: false)
        def ok = Limit.new(end: nil, opt: "text").detail
        def external = Limit.new(end: 1, opt: read_input).detail
        def recursive = recursive
      end
    APP
    relation = FrozenGateway.relation(FrozenGatewayTest::CODE)
    proofs = FrozenPaths.observe(client,relation)
    assert_equal :absent, proofs.fetch(:a)[:kind]
    assert_equal :present, proofs.fetch(:b)[:kind]
    assert_equal %i[build via], proofs.fetch(:a)[:via]
    assert_equal :present, proofs.fetch(:ok)[:kind]
    assert_equal :unknown, proofs.fetch(:external)[:kind]
    refute proofs.key?(:recursive)
    assert_empty FrozenPaths.observe(client.sub("def via","def a"),relation)
    refute FrozenPaths.observe(client.sub("end: false, ",""),relation).key?(:a)
    refute FrozenPaths.observe(client.sub("via.detail","via&.detail"),relation).key?(:a)
    refute FrozenPaths.observe(client.sub("opt: false","**options"),relation).key?(:a)
  end
end
