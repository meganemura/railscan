# frozen_string_literal: true

# Check each route to the query. A collection goes through its scope.
# A model uses all. Both use the same query as a plain relation.
require "minitest/autorun"
require_relative "query_builders"

class QueryBuildersTest < Minitest::Test
  def test_the_three_receivers_share_the_query_but_only_the_proxy_needs_its_scope
    rows = Contracts::QueryBuilders.gives
    Contracts::QueryBuilders::NAMES.each do |name|
      entries = rows.select { _1.fetch(:registry) == name }
      assert_equal 3, entries.size
      entries.each do |row|
        assert_includes row.fetch(:by), "ActiveRecord::QueryMethods##{name}!"
        proxy = row.fetch(:method).include?("CollectionProxy")
        assert_equal proxy, row.fetch(:by).include?("ActiveRecord::Associations::CollectionProxy#scope")
      end
    end
  end

  def test_only_the_chain_class_can_answer_the_model_interface
    owner = "ActiveRecord::QueryMethods::WhereChain"
    rows = Contracts::QueryBuilders.gives.select { _1.fetch(:answered_by) == owner }
    assert_equal %w[associated missing not], rows.map { _1.fetch(:registry) }.sort
    rows.each do |row|
      assert_includes row.fetch(:by), "#{owner}#initialize"
      assert_includes row.fetch(:by), "#{owner}##{row.fetch(:registry)}"
    end
    contract = Class.new(Contracts::Contract)
    ["ActiveRecord::QueryMethods", owner].each do |source|
      assert_raises(ArgumentError) do
        contract.gives "%{model}::_WhereChain#other", "(?) -> untyped", by: ["#{owner}#not"],
          expands: "models", registry: "other", answered_by: source
      end
    end
    assert_raises(ArgumentError) do
      contract.gives "%{model}::_WhereChain#not", "(?) -> untyped", by: ["#{owner}#not"],
        expands: "models", registry: "missing", answered_by: owner
    end
  end
end
