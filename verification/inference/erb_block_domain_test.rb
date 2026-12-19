# frozen_string_literal: true
require_relative "erb_block_domain"
require "minitest/autorun"

class ErbBlockDomainTest < Minitest::Test
  def test_literal_calls
    assert_equal({"id"=>"::String"},ErbBlockDomain.site('<%= tagger id: "tagger" do %>',:tagger,0))
    assert_equal({},ErbBlockDomain.site('<%= tagger "text" do %>',:tagger,1))
    assert_nil ErbBlockDomain.site('<%= tagger input do %>',:tagger,1)
    assert_nil ErbBlockDomain.site('<%= tagger **args do %>',:tagger,0)
    assert_nil ErbBlockDomain.site('<%= other.tagger do %>',:tagger,0)
  end
  def test_unknown_caller
    fn = Prism.parse("def tagger(**kw,&block); target(**kw,&block); end").value.statements.body.first
    texts = {"a.erb"=>'<%= tagger id: "tagger" do %>'}
    assert_equal 1,ErbBlockDomain.sites(texts,fn,"x.rb").size
    assert_nil ErbBlockDomain.sites(texts.merge("b.erb"=>'<%= send("tagger") %>'),fn,"x.rb")
    assert_nil ErbBlockDomain.sites(texts.merge("b.rb"=>"tagger"),fn,"x.rb")
  end
end
