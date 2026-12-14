# Model find

`find` on a model class: `Parcel.find(id)`.

## What it writes

For each model whose table has the `id` column that `create_table` adds, one `def self.find` on the model class:

- One value that is not a list gives the record.
- A list of values gives a list of records.
- Two or more values give the record or a list. `find(1, 1)` and `find(1, nil)` give the record, because Active Record drops nil and repeated ids before it decides.
- A block and no value give a record or nil: this `find` is Enumerable's.
- With the aliases of the strong parameters contract in the signatures, a permitted scalar is one value, and a raw read such as `params[:id]` gives the record or a list, because the request decides whether the value is a list.

The record is written as `instance`, not as the model's name, so a class that inherits from the model gets its own records.
A call that raises needs no result: `find(nil)` and an id with no row raise.

A model keeps the untyped `find` when its table has no such `id` column, when the model defines `id` itself or gives it a class of its own, or when a signature before this contract declares its `find`. The report lists each with its reason in `left`.
The contract types no model when a file of the application under `app/` or `lib/` defines a `find`, because which model that method answers for is a question of dispatch.

## What it stands on

- The marker lines of `FILES` in the locked Active Record, each in a reviewed or observed method: `Core::ClassMethods#find` and `cached_find_by`, and `FinderMethods#find`, `find_with_ids`, `find_one`, `find_some`, and `find_some_ordered`.
- `model_find_conformance.rb` runs each case of the model through a model of its own with and without a default scope, in a database in memory. It also holds that a scalar of each permitted class gives a record or raises, and that a list read from the parameters gives a list.

## Why it is right

`ModelFind.lean` follows `find_with_ids` for one value, a list, and several values, on every table.
It proves what each form gives when it does not raise (`one_gives_a_record`, `list_gives_records`, `many_gives_a_record_or_records`), that two values can give the record (`many_can_give_a_record`), and that a record it gives is a row of the table (`a_record_is_a_row`).
`shapes` is the table of results by form. Two theorems hold it to the model: whatever a call gives is in the table (`a_result_is_a_shape_of_its_form`), and a call gives each entry (`every_shape_is_given`).
The checker `accepts` takes the overloads of one model, with two theorems for every list of overloads: an accepted overload names every result of its form (`accepted_covers`), and nothing else (`accepted_exact`).

`model_find_certificate.rb` hands the checker the overloads as the written RBS holds them, for each model the report names.
The two sides come from two places: the generator writes the overloads from text of its own, and the table of results is the Lean model's.
`model_find_certificate_test.rb` shows that Lean refuses a result that lost a shape, gained one, or names the class, a form that is gone, and a model with no `find`.

## What it assumes

- No module that a typed model includes or extends sets another primary key or defines `find`.
- A typed model's table has the columns of the schema file.
- A value read from the parameters is what the strong parameters contract says it is.
