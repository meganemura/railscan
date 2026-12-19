# Reaching the read after a branch

After each_cleanup.md's full replay, run from the repository root

    d=verification/derive/peer6/m7
    export LEAN_PATH=tmp/r91/breaksuite1
    lean -o "$LEAN_PATH/BreakJoin.olean" $d/BreakJoin.lean
    ruby $d/break_paths.rb tmp/r91/paths1

BreakPaths.cover and realize relate every reaching execution to the
enumerated histories and conversely, for a finite nondeterministic tree.
The empty history reaches the read. Aborting has no history. An empty
inventory cannot derive a type. BreakPaths.sound removes the explicit
membership premise from BreakJoin.sound. Acceptance requires canonical
order and multiplicity including equal branches. This is stricter than
set equality. The code tree has to be anchored independently of the
reported inventory. The tree itself, fixed initial send, Prism lowering,
dispatch, receiver identity and effect classification are still trusted.
Do not omit a guard write or treat a rescued exception as an abort.

The 147 synthetic methods vary two arms and a guard. Respectively 35,
24 and 35 results are projected with a plain flag, an unknown guard
write and a nil guard write. 50 cases have a surviving opaque write and
three have no reaching arm. Independently compare the RBS result with
the Ruby cases under the fixed input grammar. Parameters are fixture
domains. There is no product or authored-slot gain. All 252 one-path
deletions and 96 guard-effect omissions fail, including variants whose
unmodified versions were already withheld.

## Compositional alternative

    LEAN_PATH=tmp/r91/breaksuite1
    export LEAN_PATH
    sed '/^def main /,$d' $d/BreakPaths.lean >$LEAN_PATH/BreakPaths.lean
    lean -o "$LEAN_PATH/BreakPaths.olean" $LEAN_PATH/BreakPaths.lean
    ruby $d/path_summary.rb tmp/r91/paths2

PathSummary.complete characterizes the set of possible final values for
the named cell from a fixed initial store. The intermediate domain has
four atomic values and an arbitrary value. Deduplication bounds the number
of distinct states. Compare all 147 projections against the previous
readback, then compose 64 independent binary choices. The last store
leaves Integer or nil, an opaque suffix kills both and an opaque prefix
does not matter. No explicit enumeration of the 2^64 histories is needed.
Branches here are independent. Reusing a stable local condition can
make the model an overapproximation of concrete execution.

## Correlation of a local Boolean

    sed '/^def main /,$d' $d/PathSummary.lean >$LEAN_PATH/PathSummary.lean
    lean -o "$LEAN_PATH/PathSummary.olean" $LEAN_PATH/PathSummary.lean
    ruby $d/guarded_write.rb tmp/r91/guards1

GuardedWrite.reached gives both directions for the final Boolean
and the observed cell in the finite program model. An opaque write
may change the entire heap while preserving the local flag. Use forget
when the flag can also change. Treating a second flag test independently
admits impossible paths. A repeated unknown input is not correlated
with its previous use unless that fact is represented explicitly.

Fixture comparison (1280 definitions) uses four arms and five ways
to transform the flag. Independent tests yielded 425 results. Tracking
the flag yielded 459, including 100 newly derived and 36 narrowed.
66 old candidates had no normal exit in the finite input matrix.
540 are held for unknown writes and 281 for no reaching read.
The fixtures co-generate IR and Ruby and reparse the RBS, without
proving extraction. The block result assumed at entry is String
from a nonempty literal array and a direct break with no intervening
effects. No setter interception or external mutation of locals.

### Combined replay

After the frozen break suite, traffic3 and kwtools setup:

    bash verification/derive/peer6/m7/replay_paths.sh tmp/r91/pathfull1

Choose a fresh destination. guards/changes.json includes the Ruby body,
old and new return tags, and classification per definition. In run165
the else branch first invalidates the field but the same else branch
later writes 1. Independent tests admit the spurious combination of
invalidation and no repair. The conditional signature gains a result
of String | Integer. The unmodified flag group gains 20 and loses 10
unreachable results. The flipped group has the same counts. Each fixed
flag gains 30 and loses 23. Forgetting the flag changes no results.
The two other application experiments are described in topic_take.md
and story_finder.md. Never combine their alternative output files.
