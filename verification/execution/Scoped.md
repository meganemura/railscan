## Transactions with block locals

Scoped.run is a dispatch-dependent adapter over the pinned Body.run,
not a new default for all calls named transaction. Select only a single
top-level sendBlock with no passed arguments or formal parameters, one or
more distinct block-local names, and self or a simple constant receiver.
For other shapes or denied admission it returns unknown. Keep the old
sendBlock rule for unrelated synchronous methods. Do not use its done
contract to represent a Rails rollback: the exceptional exit bypasses done.

* T-SITE requires Rails transaction dispatch at this site, no receiver
  effects on local bindings, correct Prism locals, ordinary synchronous
  yield, and a World.rollback classification. Revoke on binding changes,
  method replacement, hidden receiver effects, or different rollback classes.
* T-FINISH requires a plain outer completion for the direct interpretation
  of the body result. Revoke on commit callbacks or other finalization
  effects. Finalization can replace true with nil. Commit.closePreserves
  transfers a value predicate across either modeled exit only if it includes
  nil. It does not preserve heap-dependent membership without a separate
  frame proof.
* T-DB is a distinct trace projection with two initially false columns, two
  update! calls, last result returned, non-nested outer transaction and only
  the tested save/commit callbacks. Withdraw for savepoints, exceptions,
  external writes or additional callback paths. No database reconstruction
  from the Ruby heap or the outer value is implied.

Scoped.frame restores the prior local bindings by name and preserves the
post-body heap; it does not demand list-order equality. Scoped.normal
exposes the dedicated Allows derivation for a peer proof. The selector used
by scoped_test.rb admits synthetic examples. On application inputs only
the number of matching shapes is counted, never an authorized dispatch.
No existing coverage row changes.

Run bash record.sh. To count shapes separately, set LEAN_PATH to the
directory containing Body.olean and BUNDLE_GEMFILE to the shop Gemfile,
then bundle exec ruby scoped_test.rb FIRST/rows.json SECOND/rows.json.
