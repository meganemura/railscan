# frozen_string_literal: true
require_relative "normal_reflection"
require "minitest/autorun"

class NormalReflectionTest < Minitest::Test
  def test_explicit_value_bypasses_guard
    a = {"name"=>"Child","associations"=>[{"name"=>"detail_body","model"=>"Detail"}]}
    b = {"name"=>"Other","associations"=>[]}
    solve = ->(xs,omit) { NormalReflection.filter(xs,"detail_body","Detail",omitted:omit) }
    assert_equal ["Child"],solve.call([a,b],true)[:surviving]
    assert_nil solve.call([a,b],false)
    assert_nil solve.call([b],true)
    assert_nil solve.call([a,a],true)
    a["associations"].first["held"] = true
    assert_nil solve.call([a,b],true)
  end
  def test_guard
    guide = "def helper(r,k,value:nil); title = 1; value = r.lookup(k).content.to_s if value.nil?; store(r); end"
    solve = lambda do |s|
      parsed = Prism.parse(s)
      assert parsed.success?
      NormalReflection.dominates(parsed.value.statements.body.first,:store,"lookup")
    end
    assert solve.call(guide)
    assert_nil solve.call(guide.sub(".content","&.content"))
    assert_nil solve.call(guide.sub("store(r)","r = other; store(r)"))
    assert_nil solve.call(guide.sub("value:nil","value:true"))
    assert_nil solve.call(guide.sub("title = 1","value = true"))
    assert_nil solve.call(guide.sub("title = 1","store(r)"))
  end
end
