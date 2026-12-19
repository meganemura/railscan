# frozen_string_literal: true

# Runs insert, insert_all, insert!, insert_all!, upsert, and upsert_all on
# the bundle's own Active Record and SQLite3, on a table of its own in
# memory: on a relation and on the model's class, with nothing to insert,
# with returning:, and without prepared statements, and hands the contract
# the class of each value with its count of rows. It also checks that each
# receiver and the connection answer every method on the way with the def
# of the locked files. It runs in the bundle that the conformances share,
# whose application gives Active Record.

require_relative "../../../conformance"

module SigfactoryRowInserts; end

Contracts::Conformance.run("row_inserts", database: :memory, plan: :required) do |check|
  check.table(:sigfactory_inserted_rows) do |t|
    t.string :label
    t.index :label, unique: true
  end
  row = SigfactoryRowInserts.const_set(:Row, Class.new(ActiveRecord::Base) { self.table_name = "sigfactory_inserted_rows" })

  root = Gem.loaded_specs.fetch("activerecord").full_gem_path
  names = %i[insert insert_all insert! insert_all! upsert upsert_all]
  names.each do |name|
    check.holds("a relation answers #{name} with Relation of the locked file") do
      method = row.all.class.instance_method(name)
      method.owner == ActiveRecord::Relation && method.source_location&.first == File.join(root, "lib/active_record/relation.rb")
    end
    check.holds("a model's class answers #{name} with the delegate line of Querying") do
      method = row.singleton_class.instance_method(name)
      method.owner == ActiveRecord::Querying && method.source_location&.first == File.join(root, "lib/active_record/querying.rb")
    end
  end
  check.holds("InsertAll answers execute with the def of the locked file") do
    [ActiveRecord::InsertAll.method(:execute), ActiveRecord::InsertAll.instance_method(:execute)].all? do
      _1.source_location&.first == File.join(root, "lib/active_record/insert_all.rb")
    end
  end
  statements = "lib/active_record/connection_adapters/abstract/database_statements.rb"
  sqlite = "lib/active_record/connection_adapters/sqlite3/database_statements.rb"
  adapter = "lib/active_record/connection_adapters/abstract_adapter.rb"
  owners = {
    exec_insert_all: ["ActiveRecord::ConnectionAdapters::AbstractAdapter", "lib/active_record/connection_adapters/abstract/query_cache.rb"],
    internal_exec_query: ["ActiveRecord::ConnectionAdapters::DatabaseStatements", statements],
    internal_execute: ["ActiveRecord::ConnectionAdapters::DatabaseStatements", statements],
    raw_execute: ["ActiveRecord::ConnectionAdapters::DatabaseStatements", statements],
    log: ["ActiveRecord::ConnectionAdapters::AbstractAdapter", adapter],
    with_raw_connection: ["ActiveRecord::ConnectionAdapters::AbstractAdapter", adapter],
    perform_query: ["ActiveRecord::ConnectionAdapters::SQLite3::DatabaseStatements", sqlite],
    cast_result: ["ActiveRecord::ConnectionAdapters::SQLite3::DatabaseStatements", sqlite]
  }
  row.with_connection do |connection|
    check.holds("the connection is SQLite3's adapter itself") { connection.instance_of?(ActiveRecord::ConnectionAdapters::SQLite3Adapter) }
    owners.each do |name, (owner, file)|
      check.holds("the connection answers #{name} with #{owner} of the locked file") do
        method = connection.class.instance_method(name)
        method.owner.name == owner && method.source_location&.first == File.join(root, file)
      end
    end
  end

  results = {}
  result = ->(label, value) { results[label] = [value.class.name, value.columns.size, value.affected_rows] }
  check.observing do
    result.(:relation_insert, row.all.insert({ label: "a" }))
    result.(:relation_insert_all, row.where(label: "x").insert_all([{ label: "b" }, { label: "c" }]))
    result.(:relation_insert_bang, row.all.insert!({ label: "d" }))
    result.(:relation_insert_all_bang, row.all.insert_all!([{ label: "e" }]))
    result.(:relation_upsert, row.all.upsert({ label: "a" }, unique_by: :label))
    result.(:relation_upsert_all, row.all.upsert_all([{ label: "f" }, { label: "g" }], unique_by: :label))
    result.(:class_insert, row.insert({ label: "h" }))
    result.(:class_upsert, row.upsert({ label: "h" }, unique_by: :label))
    result.(:class_upsert_all, row.upsert_all([{ label: "i" }], unique_by: :label))
    result.(:empty_insert_all, row.insert_all([]))
    result.(:returning_insert, row.insert({ label: "j" }, returning: [:id]))
    result.(:returning_upsert, row.upsert({ label: "j" }, unique_by: :label, returning: [:id]))
    row.with_connection do |connection|
      prepared = connection.prepared_statements
      unprepared = false
      connection.unprepared_statement do
        unprepared = !connection.prepared_statements
        result.(:unprepared_insert, row.insert({ label: "k" }))
      end
      check.holds("the statements ran with prepared statements on and then off") { prepared && unprepared }
    end
  end
  check.holds("every value is an ActiveRecord::Result") { results.values.all? { |name, _, _| name == "ActiveRecord::Result" } }
  check.saw(results: results.transform_values { |_, columns, rows| [columns, rows] })
end
