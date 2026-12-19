# Transaction normal exits

Run from 063f4fc5 with P set to the absolute verification/inference path.

    bundle exec ruby -Itest "$P/tx_normal_live.rb" scarp > /tmp/tx-sc
    bundle exec ruby -Itest "$P/tx_normal_live.rb" steep > /tmp/tx-st
    ruby "$P/tx_normal_compare.rb" /tmp/tx-sc /tmp/tx-st
    ruby "$P/tx_normal_test.rb"

The first snapshot keeps the generated signatures. The second assumes
the proposed adapter contracts for Relation#delete_all and #update_all
in the temporary shop. The third adds app candidates. The denominator
is all six added methods and their five required positional parameters.
Call and diagnostic comparisons include the original Coupon file too.

An ordinary transaction may return nil on rollback. A next literal is
a normal block result. A nonlocal return, a break, an unknown next,
a nested block in the terminal expression or a missing contract keeps
that result open. Join simple callers in subsequent rounds. Require
the exact same observed target on both checker runs. The untyped raw
argument stays in the denominator. The runtime check is a separate
temporary Shop process exercising nine cases on an unsaved record.
No claim is made about a real app, an unreviewed adapter, or a rename.

Set TX_POLY=1 on both live runs and the comparison to retain a
single captured method argument as a type variable when returned via
next. The block read must resolve exactly one lexical scope outward.
Do not specialize the external argument from observed calls. The
signature joins the variable, normal adapter result and rollback nil.
Calls to a polymorphic result require instantiation, so the simple
caller rule does not consume it.

TX_CLIENTS=1 with TX_POLY=1 additionally substitutes literal arguments
at exact single-target calls in a later round. A string argument keeps
the string alternative, while nil adds no new alternative. This is an
upper bound and does not use the truthiness of the argument to remove
other results.

TX_NESTED=1 adds three non-terminal Array#each sites. The iterator
consumes next and break, but return leaves the enclosing method. Record
jump offsets and targets. Reject writes, ensure, and opaque return values.
Both checkers agreed on 12/18 conditional slots (11 returns, one generic
argument), 45/47 typed calls and two unchanged diagnostics on 063f4fc5.

TX_FINAL=1 covers a terminal each on a fresh, nonempty literal array.
Join the receiver with literal break values, method returns and rollback
nil. An iterator-local next never contributes its argument. An unknown
break or array element prevents this derivation. Replay all four flags
together on both live runs and the comparator.

TX_JOIN=1 adds two local joins and assumes a generated, model-specific
Relation#to_a contract. The other arm is a fresh empty array. Require
an immediate each with no writes, intervening sends, or escapes of the
container. Keep both empty-array diagnostics. Only the final snapshot
derives the two nullable arrays. A reassignment, nonempty alternative,
or missing contract invalidates the join.

TX_YIELD=1 with TX_JOIN=1 records implicit it and explicit single
parameters as distinct block slots. For break and return join the
element with the empty path and rollback nil. The runner exercises an
inserted record and the fresh empty alternative. With all six switches,
17/17 returns and 1/12 method parameters are conditional. Count the
block slots separately. Never turn those candidates into rename proofs.

TX_ATTRIBUTE=1 additionally parses the generated class (not the unsaved
interface) for a single zero-argument reader type on a loaded element.
This relies on no STI/override and an accurate reader contract. Reject
conflicting targets. A missing checker target remains untyped in call
counts. The generated nullable date keeps nil via the transaction union.
A custom cast with no contract remains open even on a NOT NULL column.
All seven flags give 19/20 conditional returns and 1/15 arguments,
84/89 typed calls and nine diagnostics in each of the three snapshots.

TX_FIELD=1 adds six methods and two storage slots. Before the field
rule, checker bodies already resolve the three forwarding writes.
Only the selection reader and its nullable field are incremental.
All observed writers must have known summaries. This assumes the file
contains the entire writer population, including inherited and generated
code. It is not a closed-world certificate. The external pending writer
blocks the pending field and its reader. Reject indirect writes.

TX_IDENTITY=1 permits a bare argument-to-ivar assignment to preserve the
argument on normal exit. The parameter and return share a fresh variable,
but that variable cannot escape to a storage contract or a different
invocation. Compare the same 47 slots (26 returns, 19 required inputs,
two fields) with and without TX_IDENTITY. The control with TX_FIELD
reports 25/47 and the identity run 27/47. Include the open pending read,
custom code, and all external predicates in the denominator.

For a same-boot comparison use these eight flags in all three runs:

    export TX_CLIENTS=1 TX_POLY=1 TX_NESTED=1 TX_FINAL=1
    export TX_JOIN=1 TX_YIELD=1 TX_ATTRIBUTE=1 TX_FIELD=1
    for k in scarp steep; do
      TX_NO_FIELDS=1 bundle exec ruby -Itest -Iverification "$P/tx_normal_live.rb" "$k" > "/tmp/no-$k"
      bundle exec ruby -Itest -Iverification "$P/tx_normal_live.rb" "$k" > "/tmp/field-$k"
      TX_IDENTITY=1 bundle exec ruby -Itest -Iverification "$P/tx_normal_live.rb" "$k" > "/tmp/id-$k"
      ruby "$P/tx_normal_delta.rb" "/tmp/no-$k" "/tmp/field-$k" "/tmp/id-$k"
    done
    TX_IDENTITY=1 ruby "$P/tx_normal_compare.rb" /tmp/id-scarp /tmp/id-steep

The delta script rejects changes in the boot, input, initial snapshots,
diagnostics, dispatch outcomes or previously typed slots between variants.
It reports added positions, including three forwarded writes already
recognized by the checker before the field pass. The empty-array warnings
are pre-existing in the extended input. No application code is rewritten.

Add TX_DISPATCH=1 to the identity runs and comparator to capture method
owners from a separate temporary Rails runner. All three readers have
the same generated owner, including the unresolved custom cast. The
observed String is not a general return contract. Do not upgrade the
static dispatch sites or claim a shared runtime boot from this sample.

TX_CAST=1 with all prior positive flags adds a separate runner check for
the attribute type, string column, cast source digest and owner chain.
Allow only forwarding super followed by a nullable core String transform.
The runner is a separate boot, so equivalence remains a premise. Revoke
on a changed cast implementation, owner, column or digest. A nullable
String replaces no global contract. It contributes String and nil to
custom_code, bringing the position comparison to 28/47. Re-run with
tx_normal_delta.rb on field, identity, and cast logs in that order.

With all positive flags above, add TX_POST=1 and TX_CONSUMERS=1 to
the live, compare and delta commands. Toggle TX_EFFECT=1 only for the
second live/compare pair. Pass the control and effect logs to delta
for each checker. An exact same-self setter sequence followed by a
bare reader uses only the last assignment on normal exit. Withdraw on
a different receiver, a conditional or intervening call, a changed
body or dispatch, or possible concurrent mutation. Do not generalize
this postcondition to the open field. The four wrapper signatures are
candidates only. Their bodies remain untyped in both checkers.
Four consumer bodies and one generic parameter improve (28 to 33 of
58 slots). Compare the same 34 methods, 22 inputs and two fields.

Run COUNT_BRANCHES=1 ruby write_effect_test.rb ROOT on the pinned
264d5897677300c3bea944ac4e6aa5fa54bf1d62 source subset described in
pagination.md. Search#invalid writes its argument and a zero before
returning an entirely different value. Eight internal literal calls
and one controller site supply String. These are conditional facts
at normal continuations, not nine new application signatures. The
prior spine proof contributes the relation union only when source
digest, method, field and write offset agree. An external argument
removes the first projection. Preserve the integer and keep the global
reader open. No boot, dispatch or official measurement is claimed.

TX_MULTI=1 with all preceding positive flags (including TX_EFFECT)
adds a multi-write helper and three generated readers. Baseline retains
the independently typed integer counter and relation union. Toggle
TX_PROJECT=1 only for treatment. Run tx_multi_compare.rb on control
and treatment scarp logs followed by control and treatment steep logs.
The comparator includes all 42 added methods, 25 required inputs and
five fields. It counts only body returns, explicit generic arguments,
and concrete storage, excluding generated reader declarations from
the authored-method population. The two wrapper signatures are
conditional candidates. On their clients two body returns resolve
to Integer and one call reaches String#size. Keep the reason field
open. Unlike the pinned source experiment this fixture uses a fresh
Shop database and is checked with two type checkers.

Run write_frame_test.rb on both treatment logs. An intervening selector
can reset the saved reason while still returning the same model. Require
the selector body, its generated-reader edge, the integer comparison
and both none targets. Direct and reflective reset, unknown sends and
missing dispatch evidence invalidate the projection. The source-only
nine sites remain conditional on a separate no-clobber obligation.

Run write_certificate.rb and write_certificate_test.rb on the guarded
scarp and steep treatment logs in order. The JSON binds source, boot,
candidate signatures, calls, writes and normal continuation observations.
The replay recomputes the conditional argument transfer for every
snapshot. Use tx_multi_compare.rb separately for the whole position set.
This trace is input for independent review. It does not prove the boot,
frame conditions, authenticity of the logs, or any rename.

Run COUNT_BRANCHES=1 ruby write_continuation_test.rb ROOT on the same
pinned source subset. On the taken edge the normal invalid call leaves a
truthy empty relation, so the next memo read skips perform!. Join the
untaken edge using the full producer proof. The controller writes one
memo result, one constructor result and one fresh empty tuple. The RBS
candidate also retains nil. Reject visible array mutation, a foreign
receiver, missing writer proof or an unclassified store. External aliases,
template mutations, inherited writes, constructor dispatch, callback and
boot equivalence remain assumptions. This is one source-level conditional
candidate. No denominator or production coverage is inferred.

Include app/views/search/index.html.erb (blob d1a3a7c87337b936ea7895358f808d2e3e1c956b)
in ROOT. The ERB probe normalizes output blocks and whitespace before
when for syntax only. It never evaluates the view or certifies safety.
Line 144 passes the collection to render and 148 iterates it. The first
is an escape, so the controller storage candidate remains unverified.

Add TX_RECOVER=1 to the two TX_PROJECT=1 runs and compare against
the same configuration with TX_TRANSFER=1. Set TX_RECOVER=1 on
tx_multi_compare.rb, keeping the same order. Run write_recovery_test.rb.
The effect alphabet follows peer 3 (cce06bc6, helper_readback). For
the same object and field, an unknown effect invalidates identity.
A later definite argument assignment restores it. Meet branch states
and reject unknown control flow. The wrapper body stays untyped. Its
generic parameter and two consumer bodies are new. The conditional
writer and the post-write mutation remain open. No global field type
is added. The finite check compares 22621 traces against an abstract
collecting semantics, not a proof of the Ruby extraction.

Peer 3 (80fcbc19) separates reference identity from preservation of
the input type predicate. Run heap_frame_test.rb on both transfer logs.
A shared array with an appended integer still has the same identity.
Keep a distinct heap requirement for every generic candidate. After
a local opaque call, recover only if the exact helper body consists
of literal assignments or literals. Even then, effects on aliased
receiver state, reentry and heap predicates remain explicit premises.

For alternative values keep TX_TRANSFER=1, set TX_ALT_USE=1 and
toggle TX_ALTS=1. Use TX_ALT_USE=1 on tx_multi_compare.rb. Both
runs have 54 authored methods, 31 inputs and six fields. A final
literal store can replace the argument. Join argument and false at
a conditional write if the skipped path has an exact prior false.
The conservative signatures allow String or false and nil or false
at the two calls. Three consumer returns and one generic argument
improve. No increase in resolved calls. The wrapper bodies stay open.

Add TX_LITERAL_USE=1 with TX_ALTS=1 to the positive configuration.
Run control, TX_SPLIT=1, and TX_SPLIT=1 TX_LITERAL=1. Pass three logs
per checker, scarp then steep, to literal_compare.rb. Run
literal_effect_test.rb with the control logs. TX_LITERAL=1 alone fails
the diagnostic guard because the two wrapper bodies remain broader.
Only the split plus propagation run resolves stored_length. Keep the
generic fallback. The split now groups observed literal demands by target for the
guarded effect, not a replacement for a general API.

Use TX_UNLESS=1 with the TX_LITERAL_USE control. Enable TX_LITERAL=1
and TX_SPLIT=1 for treatment. Run unless_compare.rb with control and
treatment scarp followed by control and treatment steep. The emitter
requires identical source, boot, effects and dispatch in the call-site
summary. A literal creates demand for its input class only because all
branch conditions in the accepted grammar test argument truthiness.
Preserve the open fallback. Run split_test.rb on TX_LITERAL_USE controls.

Separate batching experiment at 063f4fc5: run batch_fold_live.rb as
for tx_normal_live.rb, and batch_fold_compare.rb and batch_fold_test.rb
with the two output files. Three reductions construct the same record
map. Two checker bodies plus three nullable lookups resolve first.
Next, three projections resolve. Both fetch sites have typed results
but no observed dispatch target. Only values_at has a new target.
The captured find_each accumulator body remains open. No change to
the three empty hash warnings. Do not infer a model type from a name.
