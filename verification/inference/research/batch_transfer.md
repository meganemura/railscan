# Record folds across consumer boundaries

Research only. The checker workspace is temporary and the RBS edits are
hypotheses. Never publish these signatures as verified product output.

Use the Shop fixture at 063f4fc5, with P pointing to the absolute directory
containing batch_fold_live.rb. Use an empty temporary output directory D.

```sh
for checker in scarp steep; do
  CACHE_CASE=1 CONTEXT_CASE=1 bundle exec ruby -Itest -Iverification "$P/batch_fold_live.rb" "$checker" > "$D/cache-$checker"
  TUPLE_CASE=1 bundle exec ruby -Itest -Iverification "$P/batch_fold_live.rb" "$checker" > "$D/tuple-$checker"
done
for probe in batch_cache_compare batch_context_test batch_entry_test; do
  bundle exec ruby "$P/$probe.rb" "$D/cache-scarp" "$D/cache-steep"
done
bundle exec ruby "$P/batch_replay_test.rb" test/fixture/shop/db/schema.rb "$D/cache-scarp" "$D/cache-steep"
bundle exec ruby "$P/batch_tuple_compare.rb" "$D/tuple-scarp" "$D/tuple-steep"
```

The cache and tuple fixtures have different call inventories. Never add
their deltas. Count concrete checker body expressions separately from RBS
return types. In particular, initialize has a void signature and a Hash
body. The context snapshot uses three isolated literal array inputs to
check the three non-recursive callee bodies. Discard results outside the
corresponding invocation. Public parameter types stay unknown.

The tuple experiment preserves a rejected arm. A narrow tuple declaration
at the producer conflicts with the checker's array result. The independent
consumer arm starts from the previous RBS and derives component signatures
under the standard Array contract. Their own bodies remain untyped in the
checker. Only downstream body changes count. Reject new diagnostics.

For the Lobsters source snapshot 264d5897677300c3bea944ac4e6aa5fa54bf1d62
run batch_schema_test.rb with the source root. This reads schema.rb and
three Ruby files without loading the app. The JSON lists hypotheses and
open obligations. For actual replay, BatchReplay.check expects the model
and raw digest, file-local symbol-keyed calls, and the same-run digest
provided with those calls. Retain the pinned source and table mapping.
An absent boot, conflicting reader, changed primary key or missing edge
cannot produce an accepted witness. A matching witness still depends on
normalization, saved records, exact dispatch and closed writes. Conditional
setter operands never imply that a setter accepts only those values.

## Sparse input replay

Run batch_fold_live.rb with SPARSE_CASE=1 alone for each checker, then
pass both logs to batch_sparse_compare.rb. Also run batch_projection_test.rb
with the Shop schema and the two cache logs. The sparse run masks one
attribute in the research input only, retaining the original raw digest
and the original checker declarations. It simulates an incomplete export,
not a Rails boot with a missing database column. The two masks are separate
experiments. A complete record is withheld under both. Do not count a
conditional fetch result as observed dispatch when reached is empty.

With quantity missing, first_code remains String? and code_length becomes
Integer?. With sku missing, second_amount remains Integer? and next_amount
becomes Integer?. In both runs a single downstream call gains a target,
49 to 50 of 56. Missing sibling dispatch still invalidates the projection.

## Partial multiple assignment

Run batch_fold_live.rb with MULTI_CASE=1 for both checkers, then pass
the Shop schema and both logs to batch_multi_test.rb. Use the original
unmodified declarations. Replay the producer with each attribute masked
independently. Only the operands of individual setter calls are inferred.
Neither global setter signatures nor writable fields follow. A missing
Hash key pads both slots with nil. Unknown evidence is represented by
a missing operand type, distinct from a proven nil. The values_at edge
has no observed target here and requires the standard Hash contract.

## Conditional write compatibility

Run RELATION_CASE=1 and GUARDED_CASE=1 separately through batch_fold_live.rb.
Use the same schema and respective paired logs for batch_write_contract_test.rb
and batch_guarded_test.rb. The first fixture uses safe navigation. A missing
record supplies nil to two non-optional writer domains. In the second fixture
a single local read dominates the two writes, and next skips both on a miss.
A nullable field on a present record remains nullable. This is an operand
comparison only. The checker has no exact setter target at either site.

## Virtual writer evidence and histogram exits

With PREDICATE_CASE=1 pass the same schema and paired logs to
batch_writer_sites_test.rb. The two predicates already return bool in
generated RBS. The two unknown setter sites have candidate targets from
the iteration receiver, generated writer signature and attribute metadata.
The side table changes no checker status. Compare the pinned source with
COUNT_BRANCHES=1 ruby batch_yield_test.rb ROOT. The hypothetical entry
requires a stable discriminator and no external cache writes. Topic is
the element of the nonempty branch. Empty Story relations supply no yield.

Run histogram_live.rb in place of batch_fold_live.rb with no flags. Pass
both logs to histogram_test.rb. The collection proxy may contain unsaved
or dirty records even after an unrelated successful save. A nil key
remains possible. A bare break exits reverse_each with nil, while normal
completion returns the sorted array including the empty case. The proof
requires stable key reads within each increment. Prefix writes and custom
promotion bodies in the pinned Story method are outside this narrow rule.

## Stage comparison

From the research root use slot_matrix.rb with an application root, an
output JSON path, and four signature directories in this order: old s1,
old s2, new s1, new s2. Feed the matrix and original denominator to
stage_delta.rb. Counts use the grades in that matrix and include void.
Cross-check with the official inventory before interpreting those counts.
Never attribute a change to a specific merge from stage differences alone.

## Normalized keys, aliases and guarded groups

Use histogram_live.rb twice per row (scarp then steep), each time starting
from a new Shop at 063f4fc5. Pass both logs in that order to the test.

| Environment | Test |
| --- | --- |
| KEY_CASE=1 | association_keys_test.rb |
| COUNT_ONLY=1 | histogram_count_test.rb |
| ALIAS_CASE=1 | histogram_alias_test.rb |
| ALIAS_CASE=1 RECOMPUTE=1 | histogram_update_test.rb |
| BRANCH_CASE=1 | histogram_branch_test.rb |
| GROUP_CASE=1 | grouped_keys_test.rb |

An opaque key does not affect the integer count on normal completion.
After the array escapes, this requires a separate preservation proof.
The local alias probe retains length and terminal type together and uses
standard_tuple explicitly when tuple writes have no observed target.
A non-terminal write preserves the count. A write at or past the last
index changes the last type even when the old count slot remains intact.
A nullable pair skips the write. A separate caller flag retains both
states. The branch probe leaves that flag untyped.

A conditional group exists for each counted key only on the path where
the same local predicate is true and both use the same stable normalizer.
Repeated method calls need separate stability evidence. In particular,
the Story vote summary uses a moderator predicate, so it is outside this
local-only derivation. No permission stability is inferred from spelling.

Pass each pair of logs to histogram_matrix.rb for the checker body and
call counts. It also checks diagnostic identity, preserves multiplicity
of repeated line/name pairs, and rejects loss of a previously typed
call or concrete body. Positions with the same line and name cannot
be distinguished by this export. The Shop modes overlap and their
gains must not be added. The alias, branch and group probes do not
verify global argument types or external call closure.

POLICY_CASE=1 plus grouped_policy_test.rb replaces the local guard with
two external queries. The ordinary coverage proof must fail. In the
separate normal-only mode no stability of the predicate is assumed.
A group missing on the second query raises at nil.size under standard
Ruby. The transfer cannot prove absence of that exception. Distinguish
POLICY_CASE=safe and POLICY_CASE=rescue. Both preserve nil in the element type.
Only a literal nil rescue fallback is supported.

Combine POLICY_CASE=safe with PIPELINE_CASE=1. Pass both logs to
collection_pipeline_test.rb. The raw compact call can be unknown in
Steep. Repeat with DETAIL_CASE=1 and pass those logs to
compact_evidence_test.rb and histogram_matrix.rb. The supplemental
evidence requires a matching typed call entry from the same project.
No checker status or diagnostic is changed.

For block exit propagation run break_transfer_live.rb from a main
checkout at 1f0c526b with the test and verification load paths, once
per SIGFACTORY_CHECKER=scarp or steep, passing the checker as argv[0].
Pass the two stdout files to break_transfer_test.rb. Compare against
the MRI values before deriving any conditional correction. Projections
require exact positional arity and a direct parameter read. The call
result is context specific even for a publicly callable helper.
