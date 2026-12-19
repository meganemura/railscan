# Synchronous primary key projection and set construction

After text_new.md use the same variables and a fresh destination.

```sh
curl -fsSL https://raw.githubusercontent.com/rails/rails/439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7/activerecord/lib/active_record/relation/calculations.rb -o "$r/ids.rb"
ruby "$d/relation_ids.rb" "$app" "$r/wbfacts.json" "$r/text" "$r/ids.rb" "$r/ids"
ruby "$d/effective.rb" "$r/ids" "$r/ids/effective"
```

- rows.json de89aeb6bdc9c147725e34746832ad5780c781d98ddf815d4ab3c2b3b168f499
- partition.json da7ef9da6c2520978e3341adb75458d56bea12575c9a806639b9ef6f0912ae1c
- database_only.rbs ca6c012297d8e5d4a3795d84744079146ad15eb890d49cdcf68cb32c8074cd18
- sig/relation_ids.rbs 380ccd38f83772a945be1e4c0fa10313f1d3cc9323df7d552abcda387c2edd98

For all 20 models in the pinned boot snapshot require one non-null
integer id and inherited untyped Calculations#ids. Supply 20 local
relation overrides for synchronous calls under ordinary record and
adapter decoding. Each yields Array[Integer?]. A separate alternative
file gives Array[Integer] for projection of actual non-null database
ids. Never load both profiles. Only the former was checked through
the effective builder. The latter was parsed independently. Exclude
asynchronous promises, nonstandard projections, composite keys,
overrides and custom casts. The locked ids path delegates to pluck.
Loaded records may expose nil even when the schema is non-null.

RelationIds.sync and database prove inclusion on the corresponding
abstract rows. RelationIds.loaded characterizes the exact additional
condition for non-null loaded output. RelationIds.constructors checks
both inputs assuming a fresh ordinary active scope and the entry
arrays. Compare the effective Book::_Record method to the concern
declaration. The set model assumes extensional membership and ordinary
iteration. RelationIds.unionNil shows that selecting readers cannot
eliminate nil from editors. No claim that downstream upsert succeeds.
Withdraw on scope, schema, reader or execution mode drift. 82 mutations
rejected. Conditional sites 125 → 127/140. Twenty additional conditional
framework declarations, zero additional authored slots. Effective
replay 613/616 unchanged. This snapshot predates facts format 69.
