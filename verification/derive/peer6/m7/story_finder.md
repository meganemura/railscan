# StoryFinder normal exits
From repository root using the concern replay environment:

    d=verification/derive/peer6/m7
    o=$(mktemp -d)
    lean --run "$d/StoryFinder.lean" "$o"
    ruby "$d/story_finder.rb" "$o"

Assume standard single-primary-key Story lookup, scalar or array inputs,
no early nonlocal returns, fixed concern dispatch, ordinary truthiness and
raising RecordNotFound. The model lets the remainder succeed whenever
Array#id is not known to raise, even though current_vote= can also fail.
The equivalence is precise for this conservative model only. An alternative
filter from the setter may allow further narrowing. Scalar evidence is
about the actual fallback argument, not an earlier read of params.

The probe loads the pinned concern with synthetic SQLite models, a stub
vote lookup and controlled parameter reads. The third read can clear
@user after the admin check. Both [] and [id] then escape as arrays.
Without that mutation both raise at id. The bang method returns nil on
success because its final if skips the raise. Its instance variable may
still hold an array. The eight separately parsed RBS files are alternative
projections, never additive. Keep the wide type without supporting facts.

## Sequential filters
Run `bash verification/derive/peer6/m7/finder_stages.sh "$o"` with a
fresh output directory. FinderStages models an arbitrary sequence of
mandatory operations on the array path. The prior arrayIdRaises slot
now summarizes failure of the whole chain. A stage may count as blocking
only if every execution reaching it fails to continue normally, accounting
for any earlier effects. An exception caught inside that stage does not
qualify. The exact criterion applies to the abstract model.

With scalar, retention, id failure and setter failure varied independently,
11 of 16 profiles allow narrowing (10 without setter evidence). The
additional profile keeps the user and allows id but blocks current_vote=.
Eight extra probes substitute singleton dispatch on real returned arrays.
They show both the setter failure and successful array escape when both
operations succeed. Clearing the user bypasses either check. No change
to global declarations or safe rename permissions.

## Paired fallback contracts

    d=verification/derive/peer6/m7
    o=tmp/r91/findpair
    mkdir -p "$o"
    export LEAN_PATH="$o"
    for m in StoryFinder FinderStages; do
      sed '/^def main /,$d' "$d/$m.lean" >"$o/$m.lean"
      lean -o "$o/$m.olean" "$o/$m.lean"
    done
    ruby $d/finder_pair.rb verification/targets/lobsters tmp/r91/traffic3/full.rbs "$o"

Result.story stands for one selected model. The same theorem applies to
CommentsController#find_comment, whose first record-only call on the
candidate is story_id. At the second parameter read for comments or third
for stories the synthetic parameter source can clear the user. The first
short-ID query misses. Both [] and [id] then escape through each body,
whereas retaining the user raises on standard Array dispatch. This
requires a side effect and does not claim it occurs in a standard app.

Of 16 abstract profiles, 11 allow the narrower result. Apply the criterion
to every possible fallback path separately. Do not intersect guarantees
from unrelated arms or infer retention from the earlier admin check.
Preserve the immutable comparison input. Without these extra hypotheses
use wide.rbs as the two-result research alternative. Full reparse preserves
visibility and leaves the namespaced moderator method alone. The input
domain, callback effects, dynamic dispatch, lowering and correspondence
of the emitted nominal strings to concrete values remain assumptions.

## Normal request control

After the paired replay, run

    sed '/^def main /,$d' $d/FinderPair.lean >$o/FinderPair.lean
    lean -o "$o/FinderPair.olean" $o/FinderPair.lean
    lean $d/FinderRoute.lean
    ruby $d/finder_request.rb verification/targets/lobsters tmp/r91/traffic3/full.rbs "$o"

The isolated ActionController 8.1.4.1 receiver uses standard query parsing
and a synthetic admin, without application callbacks. Across 16 requests,
6 return single records, 4 raise on array dispatch and 6 fail lookup.
The short-ID query can match even for array input. The theorem is about
the fallback that actually returned an array. AfterAdmin records a chain
of effects, allowing loss and recovery of truthiness. FinderRoute.iffNarrow
requires the later user guard and a noncontinuing mandatory operation
exactly on reachable many-result fallbacks. This equivalence uses a model
with unrestricted short-hit and no-admin alternatives. It does not
establish which model events occurred from observing a final class.

## Route-key refinement

After replay_paths.sh use its output as the module directory, and
a fresh target for the request replay.

    d=verification/derive/peer6/m7
    export LEAN_PATH=tmp/r91/pathfull2
    lean -o "$LEAN_PATH/FinderRoute.olean" $d/FinderRoute.lean
    app=verification/targets/lobsters
    ruby $d/finder_keys.rb "$app" tmp/r91/fkeys
    ruby $d/finder_key_calls.rb "$app" tmp/r91/traffic3/full.rbs tmp/r91/fkeys

Extract the pinned route subsets in isolation without mounts or outer
constraints. Identify direct sends and two callback declarations. This
reproduces the reported 12 comments, 8 stories, 2 suggestions and 5
mod/stories routes. The scope is specific to these entries. The replay
injects path parameters without routing the request through middleware.
15 entries have required id (12 comments, 3 mod/stories). The other
12 have story_id, which does not force the primary-key argument to be
scalar. Two query forms give 30 strings and 24 arrays.

FinderKeys.onlyScalar is exact for an unrestricted query and the declared
key-change language. Keep path priority and a string id as explicit
assumptions. FinderKeys.guarded combines the result with the fallback
theorem. The identity of a setter and every intervening effect still
require evidence. The requests do not exercise production callbacks.
The 108 evaluations use actual finder bodies with controlled admin effects
and existing primary keys. On unchanged parameters, clearing the user
permits 12 arrays and leaves 15 single records. Changing id to an array
as well permits all 27 arrays. Keeping the user blocks those array paths
by the standard record-only dispatch. No global narrowing follows.
