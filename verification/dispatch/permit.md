# Checking paths to Parameters#permit

This is a shop-only experiment. The first pass uses the 1523 fixture and
probes through 7c44255a, including the 21f4bd19 inventory and the
bebdfceb analysis of mixed receivers. Reconstruct only the files below
under tmp/one from the diffs in 1523, in comment order. Apply their hunks
with patch -p3 in that directory. Link tmp/metrics to ../verification/metrics.
The directory layout lets the probes resolve ../../lib.

    6638cd8b 143dbe11 073c5cc9 0fcfbb72 2b261191 cf48e928 41bc548e
    0f85a2ed 92b9fa4c ddc5513a 9b25cf81 65e09331 0ec5bd0f

    entry_writes.rb ba56befe       permit_context.rb ced677f0
    permit_facts.rb eac7008a       permit_paths.rb 117129d4
    permit_plan.rb 3605794a        permit_probe.rb 008b3172
    permit_refinement.rb 8b4c1a40  permit_snapshot.rb 3cde00db

Check git hash-object against these prefixes. Run with the locked shop
bundle in a disposable process. The probe reopens its own fixture class.

~~~sh
ruby verification/dispatch/source_roots_test.rb
(cd test/fixture/shop && RAILS_ENV=test DATABASE_URL=sqlite3::memory: \
 TRACE_OUT="$PWD/../../../tmp/trace.json" bundle exec ruby -r ./config/environment \
 ../../../verification/dispatch/permit.rb ../../../tmp/one) >tmp/routes.json
sha256sum tmp/routes.json
~~~

Expected SHA256 d73b1c07b728ca38987216a2a056d9cece48d177d0a2c457b157fbec4f9771fd.
The report pairs each observation with a source digest, controller, entry
and branch. These are local keys within this experiment. Recompute the whole
report if any fixture, ancestor, execution context or dependency changes.
Arguments are syntax of the base reader even if a replacement bypasses it.
The four load rows and eight adverse or paired controls are separate.
The required list comes from fixture sources and the scenario specification.
The flat class inventory catches simultaneous omission from both boot lists.
It cannot see an omitted input file or prove all runtime subclasses known.

Only the two ordinary load paths survive the initial filters. A call to
install using a Hash literal precedes clean without another statement.
To apply the public axiom, prove the actual setter installs an ordinary
Parameters object, the same state persists through params, the call uses
the ordinary public permit contract with Symbol filters, and all entry,
lookup and evaluation contexts are covered. Even then only the normal
return container follows. No key type or global clean signature follows.

Loading a refinement changed typed permit.ahead on this fixture. Keeping
the refinement loaded, re-evaluating identical bytes at the same path
under using changed the result while six body and typed rows plus the
controller record stayed equal. A callback on clean entry also changed the
result without changing the source. A runtime trace is a counterexample
tool. The report deliberately certifies zero rows.

## Same literal, different writer

Restore Permit.lean from 1524 comment acfe3dba (commit 2c667f4b,
blob 06664ff3) under tmp/three. With Lean 4.36 run

~~~sh
(cd tmp/three && lean -o Permit.olean Permit.lean)
LEAN_PATH=tmp/three lean verification/dispatch/LiteralOmission.lean
~~~

In the Bool model both paths pass a literal. The only missing fact on
the child concerns the setter. Removing that child from both sides lets
acceptance succeed while Covered fails. This countermodel preserves
Installation and RailsPermit. It does not prove the Ruby to Lean mapping.
