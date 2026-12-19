# Array exits after cleanup

    bash verification/derive/peer6/m7/each_cleanup.sh tmp/r91final tmp/r91/eachcleanup2

The first path must contain the six saved sources listed by checksum in
the driver. Use a fresh output directory. The script compiles those
sources before the extension. There is no job or app execution.

ExitStack.ensureNode transports arbitrary state-dependent assertions
across a known work result. Normal cleanup must preserve the pending
assertion at the new state. A jump, return or exception supplies its own
postcondition. Unknown has no typing evidence. Cert alone establishes
neither termination nor absence of unknown. The result theorems require
a concrete successful evaluator run.

EachOrigin.trace characterizes the loop in Body.block. EachCleanup.callback
bridges enter and restore, including shadowed locals. EachCleanup.origin
requires the postcondition for every reachable callback under the state
invariant. Reach requires a successful prefix, including next. Return,
raise and unknown are never evidence for a normal iteration. Assuming
permitted standard each on the fixed array, a successful call yields
the receiver under the final invariant or a value satisfying the jump
contract in its final state. A model of dynamic array growth, forwarded
block IDs and Ruby lowering is still required before product use.

The 125 synthetic comparisons cover all triples from fallthrough, break,
next, return and raise in a singleton map with nested ensure. A fixed
observer distinguishes array, break, method return and exception message
and checks the final write. It does not distinguish next from ordinary
completion with the same value or compare exception identity.

## Calls and source dependencies

Use the compiled directory, the prior Lobsters ledger and the frozen source.

    d=verification/derive/peer6/m7
    export LEAN_PATH=tmp/r91/eachcleanup2
    ruby $d/each_first.rb tmp/r91/eachfirst2
    ruby $d/bare_effect.rb verification/targets/lobsters tmp/r74/fix tmp/r91/eachfirst2
    sed '/^def main /,$d' $d/LobsterLoop.lean >$LEAN_PATH/LobsterLoop.lean
    lean -o $LEAN_PATH/LobsterLoop.olean $LEAN_PATH/LobsterLoop.lean
    lean $d/EachLobster.lean

EachFirst.rendered relates the strings selected for two immediate break
forms to actual evaluation at block entry under standard permission.
Array[bot] denotes the empty array at this instant only. No guarantee on
writes through aliases. Compare 170 synthetic definitions with independent
RBS readback. Token text alone confuses %w[1] with [1]. Require node
kind and opening delimiter. The ten exclusions include that counterexample.

For real bodies the adapter records pending effects for three bare-break
loops. Check all 16 deletions and all 16 substitutions. The oracle models
summaries that can return, raise or be unknown, with arbitrary heap updates.
BareEffect.transfer requires outcome simulation. It does not establish
simulation from the digest or from Prism. A callee concealing a nonlocal
exit can invalidate that premise. Local reads and writes and destructuring
of traffic triples need separate validation. EachLobster uses a supplied
callback certificate. Traffic consumes the original array or null on loop
completion. Votes uses reverse traversal with original receiver on exhaustion
and requires sorted rows consistent with the counter. Slug uses an independent
string-producing continuation for every reachable post-state. Early returns,
class identity, Rails contracts and stable elements remain prerequisites.

## Full replay with dependent expressions

    bash verification/derive/peer6/m7/break_suite.sh tmp/r91final tmp/r91/breaksuite1

BreakUse.generated covers four literal results on nonempty arrays.
It proves membership for arbitrary sequences of immediate local or
instance-variable store/read pairs, singleton wrapping, and discarding
the previous expression for a constant. Ruby fixtures and IR are
co-generated. The comparison of 340 examples (length zero to three)
reads RBS independently but cannot prove source correspondence. The
model uses one implicit receiver, a fresh evaluation context, fixed
dispatch and no hidden effects between each store and immediate read.

BreakWrite.reread extends the model with a log of named stores and
opaque changes after saving the result. Each opaque event permits
any new heap. Require the log to cover all intervening effects with
the right receiver and name. A later definite store restores knowledge.
BreakWrite.arbitrary shows every value is realizable on withdrawal
in this abstraction. A more precise effect model could restrict this.
Across 341 synthetic traces, 229 were typed including 108 recoveries.
All 112 withdrawals have distinct concrete witnesses in the probe.
Do not use the result to project a global instance-variable type.

BreakJoin.sound assumes the actual write history belongs to the list
of paths reaching the read. BreakJoin.withdraw rejects the whole join
if any listed history has lost its last write. A successful empty list
is vacuous and must not produce a signature. Neither theorem proves
path enumeration or rules out any path.
