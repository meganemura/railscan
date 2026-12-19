# frozen_string_literal: true
require "minitest/autorun"
require_relative "tx_cast"

class TxCastTest < Minitest::Test
  def test_conditional
    source = "class Fold < ActiveModel::Type::String; def cast(v) = super&.strip\nend"
    base = "ActiveModel::Type::Value"
    obs = {type:"Fold",owners:[base,"Fold",base,"ActiveModel::Type::String"],
      column:"string",line:1,sha:Digest::SHA256.hexdigest(source)}
    assert_equal "::String?",TxCast.derive(source,obs)[:type]
    assert_nil TxCast.derive(source,obs.merge(column:"decimal"))
    assert_nil TxCast.derive(source,obs.merge(owners:["Decorator",*obs[:owners].drop(1)]))
    assert_nil TxCast.derive(source+"\n",obs)
    ["super&.size","Money.new(v)","super&.strip || 1","super&.strip { 1 }"].each do |expr|
      edited = source.sub("super&.strip",expr)
      assert_nil TxCast.derive(edited,obs.merge(sha:Digest::SHA256.hexdigest(edited)))
    end
  end
end
