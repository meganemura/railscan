## Join normal responses from all branches

Run under the same test environment as gateway.md with V pointing to
verification/inference. Use separate files for each experiment.

    export BRANCH_CASES=1 BOOT_LOOKUP=1
    for c in scarp steep; do
      bundle exec ruby -Itest "$V/gateway_direct.rb" "$c" > "direct-$c.log"
      BRANCH_EDGE=1 bundle exec ruby -Itest "$V/gateway_direct.rb" "$c" > "join-$c.log"
      BRANCH_EDGE=1 REST_HASH=1 bundle exec ruby -Itest "$V/gateway_direct.rb" "$c" > "rest-$c.log"
      BRANCH_EDGE=1 REST_HASH=1 OVERRIDE=related bundle exec ruby -Itest "$V/gateway_direct.rb" "$c" > "override-$c.log"
    done
    for a in direct join rest override; do
      bundle exec ruby "$V/branch_compare.rb" "$a-scarp.log" "$a-steep.log"
    done
    bundle exec ruby "$V/branch_gateway_test.rb"

The synthetic controller has seven return positions. Both checkers
recover two with direct endpoints, four with the join and five after
observing the Ruby parameter shape. A missing else adds nil. A positional
rest method with no keyword parameters takes an ordinary keyword bundle
as one hash. Require literal unique keys, no splat, the same observed
rest shape on every receiver, an accepted contract and a typed call.
With a subclass override only one position survives. An unknown local
as one arm blocks the join. Every explicit return still goes through the
existing checker. Do not use these results for product decisions.
Withdraw on signature, definition, receiver, argument shape or boot
changes. Future runtime replacement remains an assumption.

Run edge_inventory.rb ROOT > positions.json and then branch_inventory.rb
ROOT positions.json for source triage. Scan all definitions, including
singleton definitions. Leaf names, even when all leaves match, establish
neither dispatch nor a gain. Missing artifacts and unsupported branches
stay in the original denominator. Compare the original boot and site
ledger before attributing an application result.

For the early exit experiment, set EARLY_CASES=1 in both rest runs,
then add EXIT_SPLIT=1 to the second pair. Run branch_compare.rb on each
pair. The same ten returns and one external input remain in scope.
Five returns become seven. A typed Kernel raise with a bottom result,
constant argument and observed unmodified dispatch cannot supply a
normal value. Keep an explicit false return in the union. A normal
tail certificate for rejected is only intermediate evidence: the earlier
unknown return prevents a signature. The external input stays unknown.

For the positional prefix pair add POSITION_CASES=1 to the early exit
run with EXIT_SPLIT=1. Compare without and with REST_PREFIX=1. Require
the original positional count as well as the literal keyword set. The
normal result also reaches a zero-argument caller, checked independently
of the local branch witness. Seven of thirteen returns become nine.
Neither external input is typed. A dynamic keyword splat is unsupported.

Add CONTRACT_CASES=1 to both runs with the positional prefix enabled.
For the negative control, run the same gateway_direct.rb alongside the
gateway dependencies from 65e9f674. Run branch_compare.rb on each pair,
then axiom_compare.rb before-scarp before-steep after-scarp after-steep.
The control appears to recover eleven of fifteen returns, but two are
outside the contract. A stream may return a streaming body. A body made
from an array is not the assumed string. Reject both, retaining nine
returns and zero of two open inputs. Recheck all thirteen observed API
edges, including intermediate edges, against the contract premise list.
The local syntax screen cannot establish the values of arbitrary options
or rule out custom renderers. Preserve all such assumptions.

Use branch_barriers.rb ROOT arms.jsonl with branch_inventory.rb output.
This is only the syntax screen. An otherwise eligible method can still
have an unresolved early exit or incompatible receiver.

For explicit returns, repeat the contract run with RETURN_CASES=1.
Compare RETURN_EDGE=observe and RETURN_EDGE=1 using branch_compare.rb
for each pair. Include eighteen returns and two external inputs. A
single direct early keyword call, held because of an ambiguous argument,
has a separate contract witness. Verify the tail independently, even
when the checker already knows its type. The witness carries the digest
of the containing method body. Recheck the checker-specific receiver
path guard if available. No body with additional explicit exits, a
rescue, a block or a lost dispatch path qualifies for this step.
In the probe, the early response supplies String and the final redirect
supplies Integer. Their union also reaches a caller. Returning the
ambiguous conversion itself still produces no result. Both inputs remain
unknown. A tail certificate does not constitute a method result.

## Position audit

Pass an independently boot-tagged bridge, the JSON lines from
branch_barriers.rb, the matching lexical rows from combined_rows.rb
and the original facts file to branch_positions.rb in that order.
The bridge must retain the original source slot array, method bindings,
summary and the facts digest under facts. Never manufacture the digest
for a bridge collected without it. The files must share that digest,
and the checked file hash, definition, ordinal, slot identity and
matching status must agree. Inputs, already typed positions, syntax
barriers and unknown entries remain represented. A needs_dispatch
classification requests an observation and contributes no type.
The input ledger counts method positions. Retain separate field and
call ledgers when reporting the application denominator.

Run branch_positions_test.rb. A changed file, duplicate definition,
stale position, changed denominator or other boot must not gain a slot.
