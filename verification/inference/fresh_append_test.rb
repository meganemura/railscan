# frozen_string_literal: true
require "minitest/autorun"
require_relative "fresh_append"

class FreshAppendTest < Minitest::Test
  TEMPLATE = <<~'APP'
    class Pack
      def number = build(1).last
      def text = build("s").last
      def boundary(input) = build(input)
      def build(value) = insert(list: [nil], item: value)
      def insert(item:, list:) = list << item
    end
  APP

  def test_contexts
    ["list << item","list.push(item)","list.append(item)"].each do |body|
      source = TEMPLATE.sub("list << item",body)
      result = FreshAppend.solve(source)
      assert_equal [:number,:text],result.keys
      scope = Module.new
      scope.module_eval(source)
      result.each do |name,proof|
        assert_equal "::#{scope::Pack.new.public_send(name).class}",proof.fetch(:type)
        assert_equal [name,:build,:insert],proof.fetch(:trace).filter_map { _1[:method] }
      end
    end
  end

  def test_holds
    ["list << external", "list << list", "list.push(item, 2)", "list&.push(item)",
     "list.push(item, &handler)", "list.push(list.push(1).last)", "list.concat([item])"].each do |body|
      assert_empty FreshAppend.solve(TEMPLATE.sub("list << item",body))
    end
    ["build(value)", "insert(**values)", "insert(list: cached, item: value)",
     "insert(list: [*cached], item: value)"].each do |body|
      assert_empty FreshAppend.solve(TEMPLATE.sub("insert(list: [nil], item: value)",body))
    end
    assert_empty FreshAppend.solve(TEMPLATE + "class Pack; end")
  end
end

class FreshAppendGenericTest < Minitest::Test
  def test_generic
    code = FreshAppendTest::TEMPLATE
    proofs = FreshAppend.solve(code,generic:true)
    assert_equal ["Value0"], proofs.fetch(:boundary)[:args]
    assert_equal %w[nil Value0], proofs.fetch(:boundary)[:result]
    refute proofs.key?(:insert)
    obj = Module.new
    obj.module_eval(code)
    [nil,false,1,"s",[],{},Object.new].each do |value|
      result = obj::Pack.new.boundary(value)
      assert_nil result.first
      value.nil? ? assert_nil(result.last) : assert_same(value, result.last)
    end
  end

  def test_writer_expression_returns_the_rhs
    source = <<~'APP'
      class Pack
        def test = self.value = 1
        def value=(x)
          [nil] << x
        end
      end
    APP
    refute FreshAppend.solve(source,generic:true).key?(:test)
  end
end

class FreshAppendEffectTest < Minitest::Test
  def test_private_boundary
    code = FreshAppendTest::TEMPLATE.sub("  def insert", "  private\n  def insert")
    proofs = FreshAppend.solve(code,generic:true)
    effect = FreshAppend.effect(code,proofs)
    assert_equal "item: Value0, list: [nil]", effect.fetch(:inputs)
    assert_equal %w[nil Value0],effect.fetch(:result)
    assert_nil FreshAppend.effect(code+"\n",proofs)
    [code.sub("private","public"),
     code.sub("private","def second = insert(list: [], item: 1)\n  private"),
     code.sub("[nil]", "external"),
     code.sub("list << item","list.clear")].each do |variant|
      assert_nil FreshAppend.effect(variant,FreshAppend.solve(variant,generic:true))
    end
  end
end
