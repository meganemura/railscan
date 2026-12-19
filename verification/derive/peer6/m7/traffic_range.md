# Correlated aggregate columns

After lobster_loop.md and the Scarp 0.3.2 setup in kw_frame.md run

    bash verification/derive/peer6/m7/traffic_range.sh tmp/r91/traffic2

The pinned Lobsters source executes only traffic_range and
current_activity on isolated SQLite tables with fixed time. Use
Active Record 8.1.4.1 and sqlite3 gem 2.10.2. A count over an empty
interval is zero. A range over an empty three-way join instead has
two null endpoints. Compare 27 combinations of current counts against
three past histories. Of 81 samples, 19 have no matching period.
The checker rejects a changed total, a mixed-null pair and overflow.

The model assumes faithful query extraction, join and filter semantics,
common input for MIN and MAX, standard adapter decoding and ordered
columns, unchanged rows and standard Hash/Array access. Weighted
nonnegative counts must fit a signed 64-bit SQLite integer. Otherwise
withhold these signatures. SQLite promotes the overflowing expression
9223372036854775807 + 10 to real. No proof of the production bound
or of SQL compilation is claimed.

TrafficRange.correlated and rangeResult prove the joint bound from
independent nullable folds. A known endpoint implies the other is
present only for the same evaluation with bindings preserved.
The result for 351 changes from a pair of optional integers to
`([nil, nil] | [::Integer, ::Integer])`. Slot 353 remains Integer.
This is precision only. The historical research export keeps 977
withdrawn and 948 widened. Reparse all methods and require exactly
one changed declaration. Validate the two-method RBS in isolation.

In 13 synthetic Probe calls, both Steep 2.1 and Scarp 0.3.2 go from
9 to 8 errors. Passing the whole tuple now satisfies the paired
consumer. Destructuring still loses the relation across local names.
The mixed impossible pairs are still rejected. Rebinding or combining
separate evaluations invalidates cross-variable narrowing. No product
or rename change.

    3d2d00b476cb24a2c4ac27e85552a5a9eee95a6ee69a3747edd14a721d3dd053 traffic.rbs
    7de0500b8a0345417a0107180144a25c1b2bca9faef1f7c06cc2d3b949254f7b full.rbs
    d74c5b0a0ca9889e6deca80d7d29aa5b7cb996c6240f2967bd5e9012e7b0fa0d samples.json
    50de6a0d09cb08e2cf6a1f479140664f3cba6333dae52800f8d8acddc32b7332 consumers.json

After traffic_range.sh use

    d=verification/derive/peer6/m7
    o=tmp/r91/traffic2
    sed '/^def main /,$d' "$d/TrafficRange.lean" > "$o/TrafficRange.lean"
    (cd "$o"; lean -o TrafficRange.olean TrafficRange.lean)
    LEAN_PATH="$o" lean "$d/TrafficLocals.lean"

TrafficLocals.sibling transfers a guard along a finite binding trace.
Only destructuring the same aggregate reestablishes the link. Either
write loses it. Calls with hidden writes cannot be labeled unrelated.
The theorem assumes correct event classification and does not alter
the checkers.

### Correlation across statements and cache state

Run `bash verification/derive/peer6/m7/traffic_flow.sh tmp/r91/traffic3` from
the repository with the saved tmp/r74/fix and tmp/r91/loop4/full_nullable.rbs.
TrafficFlow.pairedCall transports a paired range through restricted local
assignments, branches and calls. The pinned body and 12 controls include
clobber and recovery. Prism lowering and the effect summaries remain trusted.
TrafficCache.readBack and realize characterize the possible read classes
for an abstract single key after normal stores, clears, disjoint writes
and arbitrary interference. This assumes stable dispatch, synchronous
completion, non-null integer storage after successful intensity writes,
and explicit interference for any hidden update. In isolated SQLite
the empty aggregate gives 0.5 before persistence and truthy 0 after.
For all 85 words through length three, four initial/external choices
per word gave the same class sets as the model (27 integer, 27 float,
31 both). This finite comparison cannot establish the database contract.
No concurrency guarantee or global narrowing of cached_current_intensity.
