# frozen_string_literal: true

# The contract of the statements that insert rows without building
# records: insert, insert_all, insert!, insert_all!, upsert, and
# upsert_all on a model's relation and its own object give the result
# the adapter read, an ActiveRecord::Result. The result is the adapter's,
# so the type stands only where every database configuration names
# SQLite3's adapter and the adapter answers each method on the way with
# Active Record's own def (the values of "sqlite_models"). README.md
# beside this file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; row_inserts_conformance.rb runs the
# statements on the bundle's own Active Record and SQLite3.

require_relative "../../../contract"

module Contracts
  class RowInserts < Contract
    about "insert, insert_all, insert!, insert_all!, upsert, and upsert_all on a model's relation and its own object give an ActiveRecord::Result, where every database configuration names SQLite3's adapter."
    after "row_counts"

    stands_on "activerecord",
      "lib/active_record/relation.rb" => [
        "ActiveRecord::Relation#insert: insert_all([ attributes ], returning: returning, unique_by: unique_by, record_timestamps: record_timestamps)",
        "ActiveRecord::Relation#insert_all: InsertAll.execute(self, attributes, on_duplicate: :skip, returning: returning, unique_by: unique_by, record_timestamps: record_timestamps)",
        "ActiveRecord::Relation#insert!: insert_all!([ attributes ], returning: returning, record_timestamps: record_timestamps)",
        "ActiveRecord::Relation#insert_all!: InsertAll.execute(self, attributes, on_duplicate: :raise, returning: returning, record_timestamps: record_timestamps)",
        "ActiveRecord::Relation#upsert: upsert_all([ attributes ], **kwargs)",
        "ActiveRecord::Relation#upsert_all: InsertAll.execute(self, attributes, on_duplicate: on_duplicate, update_only: update_only, returning: returning, unique_by: unique_by, record_timestamps: record_timestamps)"
      ],
      "lib/active_record/insert_all.rb" => [
        "ActiveRecord::InsertAll::<<self#execute: relation.model.with_connection do |c|",
        "ActiveRecord::InsertAll::<<self#execute: new(relation, c, ...).execute",
        "ActiveRecord::InsertAll::<<self#execute: end.tap { relation.reset }",
        "ActiveRecord::InsertAll#execute: return ActiveRecord::Result.empty if inserts.empty?",
        "ActiveRecord::InsertAll#execute: connection.exec_insert_all to_sql, message"
      ],
      "lib/active_record/connection_handling.rb" => [
        "ActiveRecord::ConnectionHandling#with_connection: connection_pool.with_connection(prevent_permanent_checkout: prevent_permanent_checkout, &block)"
      ],
      "lib/active_record/connection_adapters/abstract/connection_pool.rb" => [
        "ActiveRecord::ConnectionAdapters::ConnectionPool#with_connection: yield lease.connection",
        "ActiveRecord::ConnectionAdapters::ConnectionPool#with_connection: yield lease.connection = checkout"
      ],
      # The adapter's exec_insert_all is the method this writes on the
      # abstract adapter, which clears the query cache and calls super.
      "lib/active_record/connection_adapters/abstract/query_cache.rb" => [
        "ActiveRecord::ConnectionAdapters::QueryCache::<<self#dirties_query_cache: base.class_eval <<-end_code, __FILE__, __LINE__ + 1",
        "ActiveRecord::ConnectionAdapters::QueryCache::<<self#dirties_query_cache: super"
      ],
      "lib/active_record/connection_adapters/abstract/database_statements.rb" => [
        "ActiveRecord::ConnectionAdapters::DatabaseStatements#exec_insert_all: internal_exec_query(sql, name)",
        "ActiveRecord::ConnectionAdapters::DatabaseStatements#internal_exec_query: cast_result(internal_execute(...))",
        "ActiveRecord::ConnectionAdapters::DatabaseStatements#internal_execute: raw_execute(sql, name, binds, prepare: prepare, async: async, allow_retry: allow_retry, materialize_transactions: materialize_transactions, &block)",
        "ActiveRecord::ConnectionAdapters::DatabaseStatements#raw_execute: result = perform_query(conn, sql, binds, type_casted_binds, prepare: prepare, notification_payload: notification_payload, batch: batch)"
      ],
      "lib/active_record/connection_adapters/abstract_adapter.rb" => [
        "ActiveRecord::ConnectionAdapters::AbstractAdapter#log: instrumenter.instrument(",
        "ActiveRecord::ConnectionAdapters::AbstractAdapter#with_raw_connection: yield @raw_connection"
      ],
      # exec_insert_all passes no batch:, so perform_query prepares the
      # statement and gives a Result either way.
      "lib/active_record/connection_adapters/sqlite3/database_statements.rb" => [
        "ActiveRecord::ConnectionAdapters::SQLite3::DatabaseStatements#perform_query: ActiveRecord::Result.empty(affected_rows: affected_rows)",
        "ActiveRecord::ConnectionAdapters::SQLite3::DatabaseStatements#perform_query: ActiveRecord::Result.new(stmt.columns, rows, stmt.types.map { |t| type_map.lookup(t) }, affected_rows: affected_rows)",
        "ActiveRecord::ConnectionAdapters::SQLite3::DatabaseStatements#cast_result: result"
      ],
      "lib/active_record/result.rb" => [
        "ActiveRecord::Result.empty: new(EMPTY_ARRAY, EMPTY_ARRAY, EMPTY_HASH, affected_rows: affected_rows).freeze"
      ],
      "lib/active_record/scoping/named.rb" => ["ActiveRecord::Scoping::Named::ClassMethods#all: default_scoped(all_queries: all_queries)"]
    # The delegate line of a model's own object is held by its digest in
    # the gem's file, not by a marker: a marker in a class body holds no
    # body.
    stands_on "activerecord", "lib/active_record/querying.rb" => []
    stands_on "activesupport",
      "lib/active_support/notifications/instrumenter.rb" => ["ActiveSupport::Notifications::Instrumenter#instrument: yield payload if block_given?"],
      "lib/active_support/core_ext/module/delegation.rb" => ["def delegate(*methods, to: nil, prefix: nil, allow_nil: nil, private: nil)"],
      "lib/active_support/delegation.rb" => ["ActiveSupport::Delegation::<<self#generate: owner.module_eval(method_def.join(\";\"), file, line)"]
    at_run_time "the database configurations and the adapter a model's connection is of", guarded: "the gem reads every configuration of every environment and each model's own in the booted app, and fills the types only where all of them name SQLite3's adapter class itself, and that class answers each adapter method on the way with the def of the locked files"
    at_run_time "the rows the statement gives", free: "perform_query gives ActiveRecord::Result.empty for a statement with no columns and ActiveRecord::Result.new for one with columns, as with returning:, and InsertAll#execute gives ActiveRecord::Result.empty with nothing to insert"
    at_run_time "@lock of the adapter", free: "ThreadMonitor, Monitor, and NullLock synchronize each give the block's value"
    observed_by "row_inserts_conformance"
    assumes "a model's relation class and its own object answer insert, insert_all, insert!, insert_all!, upsert, and upsert_all with Active Record's own defs; the gem withholds the type where the app holds another"

    RESULT = "::ActiveRecord::Result"
    # The parameters of each def of Relation, as it is written.
    TYPES = {
      "insert" => "(untyped attributes, ?returning: untyped, ?unique_by: untyped, ?record_timestamps: untyped) -> #{RESULT}",
      "insert_all" => "(untyped attributes, ?returning: untyped, ?unique_by: untyped, ?record_timestamps: untyped) -> #{RESULT}",
      "insert!" => "(untyped attributes, ?returning: untyped, ?record_timestamps: untyped) -> #{RESULT}",
      "insert_all!" => "(untyped attributes, ?returning: untyped, ?record_timestamps: untyped) -> #{RESULT}",
      "upsert" => "(untyped attributes, **untyped kwargs) -> #{RESULT}",
      "upsert_all" => "(untyped attributes, ?on_duplicate: untyped, ?update_only: untyped, ?returning: untyped, ?unique_by: untyped, ?record_timestamps: untyped) -> #{RESULT}"
    }.freeze
    # The parameters of a delegate line's def, as the skeleton writes
    # them: generate writes (...) when it cannot read the target's method.
    SHAPE = "(*untyped, **untyped)"
    DELEGATE = ["Module#delegate", "ActiveSupport::Delegation::<<self#generate", "ActiveRecord::Scoping::Named::ClassMethods#all"].freeze
    # What each statement goes through after the relation's own defs, on
    # the adapter the values name.
    ADAPTER = ["ActiveRecord::InsertAll::<<self#execute", "ActiveRecord::InsertAll#execute",
      "ActiveRecord::ConnectionHandling#with_connection", "ActiveRecord::ConnectionAdapters::ConnectionPool#with_connection",
      "ActiveRecord::ConnectionAdapters::QueryCache::<<self#dirties_query_cache",
      "ActiveRecord::ConnectionAdapters::DatabaseStatements#exec_insert_all", "ActiveRecord::ConnectionAdapters::DatabaseStatements#internal_exec_query",
      "ActiveRecord::ConnectionAdapters::DatabaseStatements#internal_execute", "ActiveRecord::ConnectionAdapters::DatabaseStatements#raw_execute",
      "ActiveRecord::ConnectionAdapters::AbstractAdapter#log", "ActiveRecord::ConnectionAdapters::AbstractAdapter#with_raw_connection",
      "ActiveSupport::Notifications::Instrumenter#instrument",
      "ActiveRecord::ConnectionAdapters::SQLite3::DatabaseStatements#perform_query",
      "ActiveRecord::ConnectionAdapters::SQLite3::DatabaseStatements#cast_result",
      "ActiveRecord::Result.empty"].freeze
    # The defs of Relation each name reaches before InsertAll.
    RELATION = {
      "insert" => ["ActiveRecord::Relation#insert", "ActiveRecord::Relation#insert_all"],
      "insert_all" => ["ActiveRecord::Relation#insert_all"],
      "insert!" => ["ActiveRecord::Relation#insert!", "ActiveRecord::Relation#insert_all!"],
      "insert_all!" => ["ActiveRecord::Relation#insert_all!"],
      "upsert" => ["ActiveRecord::Relation#upsert", "ActiveRecord::Relation#upsert_all"],
      "upsert_all" => ["ActiveRecord::Relation#upsert_all"]
    }.freeze

    TYPES.each do |name, type|
      by = [*RELATION.fetch(name), *ADAPTER]
      gives "%{model}::ActiveRecord_Relation##{name}", type, by: by, expands: "sqlite_models", answered_by: "ActiveRecord::Relation"
      # The model's own object hands the call to `all`, a relation of the
      # model, with the delegate line of Querying.
      gives "%{model}::<<self##{name}", type, defined_by: "delegate(*QUERYING_METHODS, to: :all)", shape: SHAPE,
        by: [*DELEGATE, *by], expands: "sqlite_models", answered_by: "ActiveRecord::Querying"
    end

    # What each statement of the conformance gives, which it compares:
    # the columns of the result and the rows the statement changed. A
    # statement takes the primary key back by default where the adapter
    # can, and the upsert of a row that is there already changes none.
    SEEN = { results: {
      relation_insert: [1, 1], relation_insert_all: [1, 1], relation_insert_bang: [1, 1], relation_insert_all_bang: [1, 1],
      relation_upsert: [1, 0], relation_upsert_all: [1, 2], class_insert: [1, 1], class_upsert: [1, 0], class_upsert_all: [1, 1],
      empty_insert_all: [0, nil], returning_insert: [1, 1], returning_upsert: [1, 0], unprepared_insert: [1, 1]
    } }.freeze

    def self.write(page)
      page.observed(**SEEN)
      nil
    end

    def self.examples(_probe, _report) = nil
  end
end
