# frozen_string_literal: true
require "minitest/autorun"
require "rbs"
require_relative "relation_transfer"

class RelationTransferTest < Minitest::Test
  Call = Data.define(:line,:kind,:reached,:arguments)
  def setup
    @text = RelationTransfer::SOURCE
    @targets = {"::Topic.top"=>"(::Topic | nil)","::Alert.preview"=>"(::Alert | nil)"}
    @calls = [3,6].zip(@targets.keys).flat_map { |line,key| [Call.new(line,"typed",[key],[]),Call.new(line,"typed",["::Desk#stash"],[["send",@targets.fetch(key)]])] }
  end

  def test_union
    proof = RelationTransfer.analyze(@text,@targets,@calls)
    assert_equal "(::Alert | ::Topic | nil)",proof.fetch(:domain)
    sample = "class ::Desk\n  private def stash: (untyped value) ?{ (?) -> untyped } -> untyped\nend\n"
    projected = RelationTransfer.emit(sample,proof,kind: :bound)
    assert_includes projected,"[Stored < (::Alert | ::Topic | nil)]"
    RBS::Parser.parse_signature(projected)
    scope = Module.new
    scope.module_eval(@text)
    desk = scope::Desk.new
    assert_nil desk.chosen
  end

  def test_withdraw
    stale = @calls.dup
    stale[1] = stale[1].with(arguments:[["send","untyped"]])
    refute RelationTransfer.analyze(@text,@targets,stale)
    refute RelationTransfer.analyze(@text,@targets,@calls.drop(1))
    refute RelationTransfer.analyze(@text,@targets,@calls+[@calls.first])
    refute RelationTransfer.analyze(@text,@targets.except("::Topic.top"),@calls)
    ["def override(x) = @current = x","def public_entry(x) = stash(x)","alias save stash"].each do |other|
      refute RelationTransfer.analyze(@text.sub("private","#{other}\n  private"),@targets,@calls)
    end
  end
end

class RelationTransferTest
  def test_open_readers
    other = @text.sub("  private","  def external(value) = stash(value)\n  private")
    refute RelationTransfer.analyze(other,@targets,@calls)
    identity = RelationTransfer.analyze(other,@targets,@calls,open:true)
    assert_equal [:topic,:draft],identity.fetch(:edges).keys
    refute identity.key?(:domain)
    refute RelationTransfer.analyze(other.sub("@current = value","@current = value.to_s"),@targets,@calls,open:true)
    scope = Module.new
    scope.module_eval(other)
    d = scope::Desk.new
    [nil,false,[],Object.new].each do |value|
      assert value.equal?(d.external(value))
      assert value.equal?(d.chosen)
    end
  end
end

class RelationTransferTest
  def test_anchored_only
    source = @text.sub("  private",<<~'APP'.chomp)
      def a(x) = b(x)
      def b(y) = stash(y)
      def c(x) = d(x)
      def d(y) = c(y)
      private
    APP
    names = %w[b stash d c]
    calls = names.each_with_index.map { |key,i| Call.new(14+i,"typed",["::Desk##{key}"],[]) }
    proof = RelationTransfer.analyze(source,@targets,@calls+calls,open:true)
    assert_equal [:b,:a],proof[:relays].keys
    refute RelationTransfer.analyze(source,@targets,@calls+calls)
    missing = RelationTransfer.analyze(source,@targets,@calls+[calls.first],open:true)
    assert_empty missing[:relays]
  end
end
