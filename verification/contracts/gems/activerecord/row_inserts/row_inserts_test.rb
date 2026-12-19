# frozen_string_literal: true

# What the row insert contract gives the gem: insert, insert_all, insert!,
# insert_all!, upsert, and upsert_all on a model's relation and own object
# give an ActiveRecord::Result, filled with the models whose adapter is
# SQLite3's; it puts nothing on the pipeline's sheets.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "row_inserts"

class RowInsertsTest < Minitest::Test
  include Contracts::ContractCase

  def test_the_gem_gets_the_result_for_each_model_on_sqlite
    given = Contracts::RowInserts.gives
    names = %w[insert insert_all insert! insert_all! upsert upsert_all]
    assert_equal(names.flat_map { ["%{model}::ActiveRecord_Relation##{_1}", "%{model}::<<self##{_1}"] }, given.map { _1.fetch(:method) })
    assert(given.all? { _1.fetch(:expands) == "sqlite_models" })
    assert(given.all? { _1.fetch(:type).end_with?(") -> ::ActiveRecord::Result") })
    # Each stands on SQLite3's cast_result, which gives the Result the
    # statement read, so a change of it withdraws every one of them.
    assert(given.all? { _1.fetch(:by).include?("ActiveRecord::ConnectionAdapters::SQLite3::DatabaseStatements#cast_result") })
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("row_inserts", text: "class ::Parcel\nend\n", sources: {}, seen: Contracts::RowInserts::SEEN)
    assert_equal "class ::Parcel\nend\n", text
    refute report.key?(:unresolved)
  end
end
