# Row inserts

What the statements that insert rows without building records give: `Order.insert({ number: 1 })`, `Order.where(paid: true).insert_all(rows)`, `Order.upsert({ number: 1 }, unique_by: :number)`.

## What the gem ships

The types are the ones the gem ships (`gives`), for the relation class that Active Record makes for each model, and for the model's own object:

- `insert`, `insert_all`, `insert!`, `insert_all!`, `upsert`, and `upsert_all` take the parameters Active Record's own defs take and give an `ActiveRecord::Result`.

Each hands its rows to `InsertAll.execute`, which gives `ActiveRecord::Result.empty` when there is nothing to insert and otherwise what the connection's `exec_insert_all` gives. On SQLite3 that is the `ActiveRecord::Result` that `perform_query` builds, which `cast_result` hands back unchanged. The result is the adapter's, so the types are filled only with the models of an app where every database configuration of every environment, and every model's own configuration, names SQLite3's adapter class itself, and that class answers each method on the way with Active Record's own def (`sqlite_models`). Elsewhere they stay untyped.

Where a premise does not hold, or the app holds another method under the name, the method is untyped, with the reason that `sigfactory untyped` lists.

## What it stands on

- The marker lines of `stands_on` in the locked Active Record:
  - the relation's six defs;
  - `InsertAll.execute` and `InsertAll#execute`;
  - the model's and the pool's `with_connection`;
  - the methods the query cache writes on the abstract adapter, which call super;
  - `exec_insert_all`, `internal_exec_query`, `internal_execute`, and `raw_execute` of `DatabaseStatements`;
  - the adapter's `log` and `with_raw_connection`;
  - SQLite3's `perform_query` and `cast_result`;
  - `Result.empty`.
- Active Support's `instrument` gives its block's value.
- The delegate line of `querying.rb` is held by its digest, with the two methods of Active Support that make a method from a `delegate` line.
- `row_inserts_conformance.rb` runs on the booted application, on a table of its own in memory. It runs each of the six on a relation and on the model, with nothing to insert, with `returning:`, and without prepared statements. It compares the columns and the changed rows of each result with the ones the contract is written for. It also checks which def answers each name on each receiver and on the connection.

## What it assumes

- A model's relation class and its own object answer the six names with Active Record's own defs. The gem withholds the type where the app holds another.

The contract has no Lean model: the type it gives is one class, which the conformance sees on each receiver and each path of `perform_query`.
