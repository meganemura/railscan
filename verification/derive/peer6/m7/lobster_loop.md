# Bare breaks and cached vote keys

Use the frozen querychecked inventory and Lobsters source 264d5897.
From the repository root run

    bash verification/derive/peer6/m7/lobster_loop.sh tmp/r74/fix tmp/r91/loop4

The driver pins the ledger, candidate, schema and model sources. It
extracts three definitions by owner/name metadata, source offsets and
hashes. It checks bare break locations, outer sends, parameter spelling,
return spelling and visibility. The three small RBS projections pass
validation. Every declaration in the full research variants is reparsed
and compared with the edited inventory. There is no full product build.
All variants remove 977 and preserve 769 definitions and 1,143 slots.

- 18, set_traffic_style. Exhaustion of each returns the original
  palette. Bare break adds nil, also possible via the novelty guard.
  Other early exits return true. Assume ordinary interpolation, symbol
  literals, intact palette and the listed guards.
- 948, save_suggested_title_for_user!. Reverse traversal returns the
  sorted array on exhaustion or nil on bare break. Each key comes from
  a title read. Increment preserves the key, counting uses nonnegative
  integers, sorting preserves pairs, and iteration must preserve tuple
  types. Assume stable title reads within a count, standard hashes,
  arithmetic, enumeration and no interference by callbacks. Sorting
  need only be a permutation. The abstract counter does not prove vote
  totals or uniqueness. A synchronized reader gives String. A nullable
  reader gives String? even when the DB column forbids null.
- 951, title_as_slug. The each value is discarded. The final join and
  gsub have an assumed text result on normal completion. The suffix
  theorem only projects this contract. It does not derive it from Ruby.

Isolated Active Record 8.1.4.1 and SQLite execute the original vote
method on a reconstructed owner and the original SuggestedTitle model.
A pending invalid suggestion yields [["x",1],[nil,1]] despite an
unchanged non-null DB value. Reloading recovers [["x",1]]. Editing a
persisted cached row to nil yields [[nil,1]] even after saving a fresh
instance. Reload is not a universal guarantee against subsequent writes.
The other probes use source bodies with doubles. No live app is booted.

LobsterLoop.projected connects reader, accumulation and loop rules to
the selected RBS under these premises. The bridge from sources to this
model remains external. With the nullable reader the historical
projection keeps 1131 slots (757 full, 10 partial, 2 missing) and
changes one return to (::Array[[ ::String?, ::Integer ]] | nil).
full_nullable.rbs SHA256 d63a02e0dd2bbc109bfc9ede8bbd9c409f429c191622eb5d25c3b3e7f59057ba.
If no reader bound is available, remove the whole declaration including
argument slots 946 and 947 from this export. The result is 1128 slots
(756 full, 10 partial, 3 missing). No product or rename permission.

Replay the per-record cache abstraction after the preceding run.

    d=verification/derive/peer6/m7
    o=tmp/r91/loop4
    sed '/^def main /,$d' "$d/LobsterLoop.lean" > "$o/LobsterLoop.lean"
    (cd "$o"; lean -o LobsterLoop.olean LobsterLoop.lean)
    LEAN_PATH="$o" lean "$d/VoteState.lean"

VoteState.replay propagates reader eligibility through a finite trace.
Saving another instance may leave the old value visible. Reload means
a successful replacement by synchronized records with no intervening
effects. Unknown writes block recovery until such a replacement.
A complete set of traces for all yielded records is an external premise.

## Whole input certificates

After the three projection checks run

    bash verification/derive/peer6/m7/vote_batch.sh tmp/r91/loop4

Start each history at an unknown value. VoteBatch.exactBatch proves
equivalence of membership in the joined reader bound and realizability
by some listed path from some initial value, for nonempty history
lists. This is exact for the abstract transitions only. VoteBatch.result
lifts covered insertions and increments to an array or bare-break nil.
The sorted pair permutation and invariant-preserving iteration remain
premises. An empty inventory is not evidence of an empty collection.
Require a nonempty, ordered, duplicate-free inventory matching the
external required identifiers. Its completeness and the binding from
each ID to its true event sequence are still trusted.

Enumerating all pairs of histories of length zero to two gives 441
synthetic scenarios. An independent concrete-tag interpreter agrees
with the Lean choice and the parsed historical RBS variants. 36 clean,
13 nullable, 392 withheld. Five malformed inventories are withheld.
These are not application method counts.

    9ba9da252f2afef87fda98bf1c272d5098d7ea63dbb2c9f67a0aef985487d5ff inventory.json
    ecebb56970cd0ed4e0ce81c8118e00886c015a41d689de0a6477a200004416c5 checked.json

## Identity and removal

    bash verification/derive/peer6/m7/vote_identity.sh tmp/r91/loop4

After vote_batch.sh, the isolated reconstruction assigns trace tokens
using Hash#compare_by_identity. Two pending rows both have nil IDs.
Deleting one leaves the other observable. Removing both restores a
clean projection in this fixture. The old array snapshot still has
both. Reload returns an equal but distinct persisted object. Mutating
the old instance does not affect the live result. Mutating the live
one does, despite the unchanged database row.

VoteIdentity proves validity preservation for touches, removal and a
single synchronized replacement. A stale write preserves all live
histories. A clean summary after removal gives text for every survivor.
Visit and rollup compose per-yield snapshots with VoteBatch.result.
The driver checks five checkpoint inventories and rejects eleven
mutations. It assumes complete membership and event evidence, identity
stability, no untracked aliases and faithful cache transitions. It is
a fixed probe, not a general Rails event extractor. The nullable flag
compares expected outcomes only on this trace. A nullable upper bound
does not require observing nil in every execution.

identity.json d58cc02c10d5a70ded8f887feb4d71ecb4a8abab2f9f1e1d612fc5fd7a84afc2

## Independent downstream replay

From the same repository root, with a new output folder

    d=verification/derive/peer6/m7
    o=$(mktemp -d tmp/r91/vote.XXXXXXXX)
    bash "$d/lobster_loop.sh" tmp/r74/fix "$o"
    for step in vote_batch vote_identity vote_read; do bash "$d/$step.sh" "$o" || break; done

The synthetic HistogramConsumer exposes last_title and last_count by
safe navigation through the last pair. This is independent of the
separate Shop experiment. The real SuggestionsController ignores the
result at the pinned call. No additional Lobsters slots are claimed.

VoteRead.downstream composes Visit, accumulation, sorting, iteration and
pair projection. With a String or nullable String key the synthetic
signatures are () -> ::String? and () -> ::Integer?. With arbitrary
keys the first is withheld and the count remains available, even
without an intermediate voteType. The count depends on the standard
counter and pair shape, not a representable key. There are 15, 40 and
259 lists respectively across three finite tests. Readback uses the RBS
parser. Empty arrays and bare breaks yield nil in this consumer.

VoteWrites.safeRead checks composition through arbitrary finite traces
of single field overwrites and row removal. A write may also miss the
live array, for example through a detached alias. A surviving read is
nil or can be traced to a field of the original array. No guarantee of
pair identity or positional stability. Unknown effects invalidate both
fields. The model requires all writes to be represented, ordinary
dispatch, pair shape for covered operations and no subsequent hidden
effects during a read. RBS itself does not carry these conditions.

In 85 edit sequences of length zero to three, each column independently
survives in 15 sequences under a nullable key bound. Requiring no
edits would admit one sequence. Four sequences per column have only
removals or no edits. With unknown keys the count still survives in
15. Probe six configurations per sequence with fresh and held aliases.
The test uses synthetic Ruby inputs and does not prove AST coverage.

    54083f48816a7ea3d370a9fff60d970ebe1005a98276266c6edeb7a1dd7af0bd reads/reads.json
    bb4a07a9a47cc8c0dc39d1b055a0fca11f5c1216264795041b8742588e825518 reads/write_flags.json

## Transitive count-only branch

    bash verification/derive/peer6/m7/count_only.sh "$o"

After vote_read.sh, with the same folder, next.rbs should have SHA256
19b85e4b28050dd67ace405dec5a740666977cce9a231a9c93e85afb92c2bfe8.
The carrier method's result and the key return class are not emitted.
This independent model mirrors the reported missing-reader-type
experiment. It does not certify the other implementation or Shop counts.

CountOnly.transitive composes the previous field theorem with standard
nil-safe successor dispatch. CountOnly.revoke checks dependency loss.
Require dispatch of the key reader even though its return class is
not needed. All 12 single loss cases revoke next_count. A key overwrite
alone preserves the result while a count overwrite invalidates it.
A string counterexample still has succ, returning another string.
The executable driver checks a fixed inventory, not actual live method
owners. Truth of each dispatch and effect premise remains external.
The synthetic 85 inputs use a nominal Money shell and nil, false and
text keys, with empty and repeated cases.
