# Final input profile and stable Hash defaults

After raw_views.md with the same LEAN_PATH and pinned Rails tree
from editor_options.md:

```sh
lean -o "$r/EditorOptions.olean" "$d/EditorOptions.lean"
lean --run "$d/EditorReadback.lean" "$r/request/joined.json" tmp/r91/scope_read1/scope.json "$r/chain.json" "$r/raw.json" "$r/merge"
ruby "$d/editor_default.rb" tmp/r91/rails
```

Of 483 final views, the compact reader recognizes 367 ordinary
input profiles, another 72 with an opaque keyword rest and 30 exact
editor profiles across two names. The remaining 14 book_toc_tag
copies have an untyped positional. This changes readable input lists
439 to 469 across snapshots. No claim of increased authored coverage
or of complete caller coverage for the six editor inputs.

An empty map can have a truthy non-text default. Under both pinned
helper names, Hash.new(true) skips both URL writes and returns true
on a missing URL lookup. The record's existing entries alone do not
exclude this behavior. The isolated MRI experiment uses route, editor
and render doubles, returning the shared data object for inspection.

For stable nil or String defaults, withDefault proves physical writes
simulate reads via a default-aware map. A preset string avoids insertion.
All existing values remain strings. normalAndPreserved requires ordinary
symbolized options with text overrides, nullable value and conversion,
string route values, a mutable standard Hash with no key collisions or
callbacks, and the Ready-to-text renderer contract including any block.
The frame theorem ends before arbitrary rendering effects. No automatic
lifting from record syntax to these semantic premises.
