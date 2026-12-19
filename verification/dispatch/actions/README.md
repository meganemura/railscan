# Conditional controller exits

Use the research files from this folder on a separate ea8278c2 checkout.
The shop replay needs both locked Ruby bundles, Steep and an absolute
shop BUNDLE_PATH in test/fixture/shop/.bundle/config. In this experiment
Ruby was 3.4.8 and BUNDLE_WITHOUT=scarp. The generated fixture has no
handwritten RBS or attribute configuration. It loads the controller
railtie, with body typing enabled. No official target is booted.

    d=verification/dispatch/actions
    bash "$d/replay.sh"
    for name in codetriage lobsters; do
      root=verification/targets/$name
      out=tmp/action-$name
      bundle exec ruby "$d/scan.rb" "$root" "$out"
      bundle exec ruby "$d/obligations.rb" "$root" "$out"
      bundle exec ruby "$d/block_check.rb" "$root" "$out"
    done

Use b1041cb92c9dba6f7fc07f15d1bd1b6a8f429d80 and
264d5897677300c3bea944ac4e6aa5fa54bf1d62 respectively.
Always use fresh output directories. Static measurements include every
DefNode under app/controllers in the denominator. Emit research member
fragments for unique, unblocked, zero-argument instance definitions
mentioning the selected APIs. Visibility, resolution, helper identity
and source stability must be verified independently. Do not install
fragments, edit applications or use these results for renames.

Simple counts are the restricted terminal expression pass, not a product
baseline. Local adds control flow. The full pass includes assignment RHS,
same-owner helper summaries and standard redirect back paths. A missing
normal value holds the result. Returns escape the method, exceptions do
not supply normal values, rescue handlers are conservative alternatives,
and ensure can replace any exit. Unknown predicates may take both branches.
This is a conditional upper bound. It does not establish feasibility of
each member of a union. Source offsets are byte offsets. Rebuild from
scratch when any source, dispatch, helper, scope, conversion or API changes.
The normal render String assumption excludes streams, non-string bodies
and custom implementations. Disabling an API invalidates its use for
branch pruning as well as its return type.

formats.jsonl contains unresolved format positions and other exits which
must be retained. nested.json is a separate experiment for explicit
nonlocal returns. It assumes ordinary synchronous HTML/JSON selection,
exactly one registered callback on success, UnknownFormat otherwise,
and no escape or substitution of the collector. An unsupported arm holds
the method. Do not add these positions again to a format producer's count.

The synthetic suite compares all recorded diagnostics in the base,
conditional, head-axiom and held views. In the first two overlays Steep
checks the nil return on the right of a truthy OR. The held view restores
the baseline for this shape. Checking a sample of runtime inputs only
tests the assumptions. It cannot establish them for all future calls.

## Joining the format obligations

After the three scans above, extract the peer file from the specified Git object.

    git show 369b9c87b584ac83a77bc24b0a34e6b50ad1f8fd:lib/sigfactory/format_arms.rb >tmp/arms5.rb
    for name in codetriage lobsters; do
      ARMS=tmp/arms5.rb bundle exec ruby "$d/combine.rb" verification/targets/$name tmp/action-$name
    done
    f=$PWD/$d/query_trial.rb
    (cd "$(head -1 tmp/combined-actions.log)" && ruby bin/rails runner "$f")

The peer parser sees an assumed API resolver. No Scarp resolution or
product signature coverage is implied. joined.json keeps the peer arm
result (prior), the redirect extension (back), independent whole-body
exits (result), and separate restricted inputs (profile and json_only).
For nested returns only the whole body is used. Never install scoped
fragments as unrestricted declarations. Rebuild on changes to source,
API contracts, parser or request assumptions. contract.json records
input digests and counts over all controller definitions.

Lobsters has 117 baseline fragments plus 27 disjoint additions,
including two already seen in nested.json. CodeTriage has 22 plus 3.
Messages#index HTML can return the request value through an attribute
assignment regardless of what its writer returns. A template link
with a username cannot close a public input. The synthetic trial
checks five query shapes in two formats against a writer returning
a symbol. It does not execute the target's writer.

After combine.rb run the optional model pass on each target.

    bundle exec ruby "$d/models.rb" "$root" "$out"

model-exits.json adds only disjoint sites lost when model summaries are
removed. Require runtime confirmation of top-level bindings, inheritance,
standard methods and the generic Relation declaration before consumption.
Only no-argument new and explicit keyword where are covered. An empty
where call may return a WhereChain. Source ancestry alone cannot verify
boot identity. RBS syntax checking does not check generic arity.

## Boot and signature cross-check

Use the fresh isolated shop produced by replay.sh (s is its absolute path).
Run from the research checkout with d=verification/dispatch/actions.

    export LEDGER=$PWD/tmp/model-ledger.json
    f=$PWD/$d/boot_model.rb
    (cd "$s"; ruby bin/rails runner "$f")
    bundle exec ruby "$d/bound.rb" "$s" "$LEDGER" tmp/bound.json
    bundle exec ruby "$d/pending.rb" verification/targets/lobsters tmp/action-lobsters

The previous generic Relation representation is a conceptual candidate
only. For this fixture use the generated singleton declaration, including
the unsaved interface and model-specific relation. Only literal id: 1
and empty new are exercised. The ledger is trusted input from the same
boot. It pins method owner, implementation and generated signature bytes.
It cannot ensure future stability or confirm checker agreement. The
synthetic controller is parsed, not installed. Calls are assumed closed.
pending.json checks source coordinates and direct bare/self callers in
the same class body only. Exclude both pending rows from counts requiring
actual model declarations until target-specific evidence is available.

## Paired controller replay

Run from the isolated ea8278c2 checkout with the shop bundle above.
Set SCARP_LIB to the absolute scarp lib folder and SCARP_EXECUTABLE
to its binary (tested with checkout 9ade9191, debug executable SHA256
0996600a24c2658b49d8ee4eb6fd315ec92e18637976b003bf8c2a4cde790547).
Use BUNDLE_WITHOUT=scarp. Run bash /absolute/path/to/actions/paired.sh.

The synthetic controller inherits ActionController::Base and branches
on request.get?. No handwritten app signatures. Keep the generated
WhereChain and Order relation. The previous exclusion only concerns
using a record relation rule for an argumentless where call.

rounds.json records checker evidence, including early returns separately
from body types. Only the isolated API overlay changes redirect_to.
Compare all 13 call positions, effective receiver and declaration names
and seven result rows between engines in each derivation round.
Existing Steep missing-definition diagnostics remain (5 vs scarp 0).
When only the API is removed three callers still see old signatures.
retraction.json walks the reverse dependencies and restores five lines
to the original generated bytes. This assumes a single class body,
one definition per name, unique resolved calls, stable source, no
other dependencies and unchanged declaration layout. Rebuild on drift.
These results concern return slots only. Unknown block types remain.

## Multiple owners and partial invalidation

With the paired replay environment, run bash /absolute/path/to/actions/multi.sh
from ea8278c2. The synthetic child inherits index, discards its result in
independent and returns a fresh Order relation. The sibling declares a
different index. multi.json records path hashes, the baseline, both
diagnostic sets and shared results at each round. Require equality of
both checkers for the controller calls and body/early values. Only
restore signatures actually changed by this single contract overlay
inside its reverse closure. This assumes a clean baseline, one writer,
one API premise and no concurrent changes. A second shop generation
checks the entire sig directory without the overlay.

After scan.rb and combine.rb on each pinned source run

    bundle exec ruby "$d/impact.rb" "$root" "$out"

impact.json retains all source positions and conditional exit traces.
Recompute the syntactic reverse closure from scratch at each withdrawal,
keeping only unaffected summaries as seeds. Compare all 15 nonempty
subsets of four API contracts with clean solves. This static model
assumes unique same-owner implicit dispatch and the original report
and selection premises. It cannot model inherited cross-owner lookup
in the targets. The additional 22 and 3 fragments were already typed
internally and previously excluded by the direct API mention filter.
They are an export change only. Unknown block types remain.

## Two contracts and dispatch

In the same isolated shop setup as multi.sh, run bash /absolute/path/to/actions/contracts.sh.
All four subsets start from the same clean generated shop. Each checker
must agree on 26 calls and 16 method results in every round. The output
contracts.json includes the clean fixed points and changes. partial.rb
reverses each subset from the joint overlay and checks every RBS hash.
Only compare results inside this fixed single-writer overlay. The base
is generated once. Each withdrawal recomputes the conditional overlay.

dispatch_trial.rb uses real Rails dispatch on the fixture. The callback
can stop the action. On entry the selector is a closed pair of literals.
An inherited assignment and a forwarding prepend preserve String. A
replacement result invalidates the summary. Trust the fixed test body,
the callback chain and the loaded method table for this run only.
normal_trials.rb checks ordinary and malformed request shapes.

## Additional conditional return declarations

After impact.rb run from the research checkout with the same pinned inputs.

    for t in codetriage lobsters; do
      bundle exec ruby "$d/routes.rb" verification/targets/$t tmp/e3$t
    done

Use the actual output folders from impact.rb in place of tmp/e3$t.
added.rbs is a research overlay for previously missing returns only.
routes.json provides def offsets, source hashes, normal exits, assumptions
and single withdrawals. pairs.json records survivors of each of 66 pairs.
Every selected removal must match a clean solve on the missing positions.
Only use this token test for the measured rules with conjunctive evidence.
Reject unknown selectors, ambiguous paths and unverified hierarchy changes.
The source-only index assumes ordinary Rails controller dispatch without
unindexed overrides, refinements or prepend. It does not establish the
loaded application hierarchy. No target is booted by this experiment.

Assume standard request decoding and normal results of require followed
by permit, one hash key with flat symbol fields for expect, and standard
Parameters merge, except and blank?. A malformed input may raise. Only
the normal returned object is typed, never the contents of the filter.
The initialized numeric local assumes standard scalar to_i or an exception,
ordinary raise and no hidden local writes. Assignment to an attribute
returns its RHS on success. Neither the conditional declarations nor the
shop observations authorize edits.

Run memo.rb after routes.rb with the same two arguments. memo.json
contains potential callback receivers, conditionally inferred fragments
and the full controller file digest inventory. Rebuild on any inventory
change, including additions. memo_check.rb adds one competing writer at
a time to an isolated copy and checks independent retention. Its input
report remains the original definition list. Run memo_trial.rb with the
same shop runner as dispatch_trial.rb for the before-action controls.
Fresh state and no other writers are necessary. A prepended callback
can install a truthy integer before the inherited memoization executes.
A halted callback chain does not imply a nil return from a skipped call.

## Lookup exits, request consumption and job continuation

After the memo pass use the same pinned sources and output directories.

    for t in lobsters codetriage; do
      for f in finders split_flow; do
        bundle exec ruby "$d/$f.rb" verification/targets/$t tmp/e3$t
      done
    done
    bundle exec ruby "$d/continuation.rb" verification/targets/codetriage tmp/e3codetriage/continuation.json
    for f in finder_trial observer_trial split_trial; do
      (cd "$s"; ruby bin/rails runner "$d/$f.rb")
    done

Use the disposable contracts.sh shop for s and an absolute d. The job and
finder trials use SQLite transactions with rollback. Run on a fresh test
database. The target files are parsed only. All types are conditional.

finders.json records the lookup source, miss semantics and direct callback
registrations. The nominal record type implies neither persistence nor
non-null columns. first with an argument is excluded. split.json requires
stable ordinary request values and the immediately preceding successful
gsub! on the same key. ActiveSupport arrays also have split. A fresh local
may feed only the recognized pop and string fallback assignments.

continuation.json is a transfer table for the two observed callback shapes.
The selector on the transformed object must succeed before the continuation.
Do not infer a closed job signature from this. A duck object can pass the
observation and a later callback can change arguments again. The synthetic
trial uses id and code as observers, with no dependency on an external APM.

## Saved-signature join

After all static passes, extract the Integrator ZIPs 17152387650 (LB)
and 17149224389 (CT) into tmp/saved/ID. Also extract each default and
full sig-sigfactory.tar.gz under its own directory. For each pair run

    for pair in lobsters:17152387650 codetriage:17149224389; do
      t=${pair%:*}
      for f in compare_saved check_overlay; do
        bundle exec ruby "$d/$f.rb" verification/targets/$t tmp/e3$t tmp/saved/${pair#*:}
      done
    done

Use fresh output folders for each artifact. The ID-mode folder contains
only changed RBS files, for research comparison in a copy. No target is
executed. Each line must replace exactly one untyped return. Existing
typed returns, private visibility, parameters and block text are retained.
The full facts identify effective definitions by file and line plus
input digest. A concern needs a matching host. The comparison of default
uses full boot evidence, not an independent default boot. The optional
fourth argument selects another artifact's full facts when unavailable.
Label these cross-run checks separately. Matching the declaration does
not establish all dispatches or premises. Never install an overlay.

## Guards after lookup and callback entry facts

Extract LB 17156741181 and CT 17160276812 as above. Repeat the saved
join and check for 17156741181. Use the research snapshot of model
methods from the latter separately from the controller index.

    peer=tmp/saved/17160276812/rails-facts/boot.json
    for pair in lobsters:17156741181 codetriage:17149224389; do
      t=${pair%:*}
      bundle exec ruby "$d/array_gate.rb" verification/targets/$t tmp/e3$t tmp/saved/${pair#*:} "$peer"
    done
    bundle exec ruby "$d/entries.rb" verification/targets/codetriage tmp/e3codetriage tmp/saved/17149224389/full/facts.json "$peer"
    for f in array_trial order_trial; do
      (cd "$s"; ruby bin/rails runner "$d/$f.rb")
    done

Apply the generated ID-full-gate directory after ID-full in a copy.
The lookup array arm requires a subsequent missing method with no rescue.
The LB safe-navigation condition must imply that the later guard still
holds. CT assumes the ordinary current_user and collection binding.
A custom Array accepting the next call invalidates the exclusion.
Direct calls to perform bypass the callback evidence. Source order plus
boot superclass and input digests are conditional, not runtime callback
inventory. The synthetic uncached trial checks later writes. Rebuild
continuation.json and entries.json after any source or contract change.

## Isolated controller checks

Run relations.rb on the same LB source, output and saved 17156741181
arguments as array_gate.rb (omit the fourth). This models a restricted
straight-line action with a possibly missing record, conditional callback
writes and ordinary association dispatch. A callback seed means any
nonnil value has that class. It requires separate verification of all
other writes, including through mixins. Do not use it as an ivar type.

    export SCARP_RBS_DIR=$(bundle show rbs)
    for pair in lobsters:17156741181 codetriage:17149224389; do
      t=${pair%:*}
      id=${pair#*:}
      saved=tmp/saved/$id
      out=tmp/e3$t
      app=verification/targets/$t
      bundle exec ruby "$d/compose_saved.rb" "$out" "$saved"
      bash "$d/offline.sh" "$app" "$saved" "$out/$id-full-combined" tmp/$t-offline
      ruby "$d/offline_diff.rb" tmp/$t-offline
      bundle exec ruby "$d/correlation.rb" "$app" tmp/$t-offline
      ruby "$d/hold_sites.rb" "$out" "$saved" tmp/$t-offline
      bash "$d/offline.sh" "$app" "$saved" "$out/$id-full-retained" tmp/$t-checked
      ruby "$d/offline_diff.rb" tmp/$t-checked
    done

Set SCARP_EXECUTABLE as above. All measurements are offline research
only, using the saved signatures, their listed libraries and controller
Ruby files. No rewriting, templates, boot or official target pipeline.
The holds are a diagnostic isolation heuristic. They do not establish
safety. Recheck after each change. Correlation witnesses assume ordinary
logical negation, stable locals, no hidden writes or nonlocal transfers
and ordinary conditional execution. Do not suppress diagnostics with them.

## Permission and key checks

After the isolated controller checks, run bash "$d/replay_permission.sh"
in a fresh experiment tree and run permission_trial.rb with the disposable
shop runner. Use the same SCARP_EXECUTABLE. These are candidate overloads
only. The first overlay pairs the existing model Hash overload result
with an intersection requiring a true permitted? result. The raw type has
a Boolean query. Assume standard Boolean settings and no overriding
implementations. The accepted shape does not guarantee writable keys,
valid attribute values, safe mutations, or authorization of any request.
The second overlay withholds helpers whose possible top-level keys lack
a direct generated writer. The audit assumes exactly these source forms.
Dynamic filters, nested keys, alias and inherited writer coverage require
a separate proof. The overload is model-wide, so scan callers outside the
controller scope before considering production. Matching diagnostics in
the controller copy alone does not justify deployment.

Both checkers also see a temporary negative copy at all original overload
failures with raw params in place of a helper. Do not reuse prior result
directories. For a separate polymorphic projection on CT run
project_argument.rb with the same app, out and saved arguments. Repeat the
offline check and negative tests with the projected folder substituted
for guarded. The ivar may receive any value. Only the argument/return
identity is inferred, never a stable ivar type.

After permission replay, run bash "$d/cross_version.sh" with both LB
artifacts and their saved joins. It compares a fixed set of projected
definition keys. Core withholds the three new relation results depending
on callback bindings, not all signatures in the app using callbacks.
Require identical original library overload files and untouched lines.
These are two saved configurations, not separate source revisions.

    bundle exec ruby -Ilib -I"$SCARP_LIB" "$d/guard_view.rb" tmp/lobsters-guarded-checked tmp/lobsters-offline tmp/e3lobsters/17156741181-full-gate

This separate caller-only check reuses the generated correlation
witnesses on the original source SHA. The second condition is redundant
if the earlier test of the same unchanged local set a truthy error on
the falsy branch and logical negation is ordinary and side-effect free.
The checker copy has two additional expressions. Never use that copy
as source offsets for edits. The signature alone still causes diagnostics.
