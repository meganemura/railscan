# Mutable array certificates

Run `bash verification/mutable/check.sh` at the repository root. To
regenerate the stored decisions supply the absolute path of 1522's
receiver_paths.rb (625c3cc0, blob 6626d16f) as the first argument. Use
a file outside the repo's load path. The adapter pins its SHA-256.
All verification is local. No production signature is emitted.

The first seven dependencies are unchanged from 1523. ArrayGap provides
normalized splice membership and length rules. EachSuffix distinguishes
the held argument, the unvisited suffix and the re-read slot. The
fixture generator uses the original EachCertificate and SelectBound.
Setup from 43306c41 supplies the two-register heap, allocation and copy.

## Independent inputs

inputs.rb fixes 30 controls from 1523 a42db124 and the 42 binding cases
from 1522 a2e6b269. produce.rb runs the actual 625c3cc0 ReceiverPaths
guard on both local checker reports. Its nominal oracle is restricted
to direct unqualified constructors in this fixture. It records the
initial and guarded argument fields and requires byte-for-byte agreement
between backends. This isolates the guard and is not a full Writer run.
Each decisions.json tuple has group, index, source digest, expected
constructor, initial argument type and reported argument type.

replay.rb binds each row to this inventory and a separately specified
finite lowering for the sealed templates. It tests the reported decision
and its inverse in Lean. It also tests removing a path and compares
ordered elements with a synthetic MRI run (truthy external argument).
A singleton pop override is an unsupported barrier, with no post-state
claim. The false alternative with an unassigned b cannot reach each.
A local used only once can be inlined. Reversing a singleton, discarded
pure reads and shadowing an outer name in a read-only block have no
storage effect here. The compiler for general Ruby is not proved.
The producer supplies decisions, not a proof of path completeness.

## Theorems and limits

Mutable.composed bounds any final heap cell by
its initial contents and the writes, including generated nil. Ordered
post-state replay can regain precision after a deletion. The check
requires nonempty normal paths and contents. A barrier makes the entire
path ineligible. Outside this fragment, exceptions, coercions, hidden
writes, dispatch changes, alias escape and unknown effects require
separate evidence. Positive evidence concerns ordinary arrays, ordinary
constructors with exact class correspondence and covered paths.

Mutable.observations is a per-cursor bound after any finite number of
batches. Find hits use held values, each returns the mutated object and
select re-reads the slot on a truthy return. A missing slot can contribute
nil even without a gap. A find miss needs its own fallback rule.
Mutable.findHit composes the post-state check with EachSuffix.hitOrigin.
Mutable.rename additionally requires Flow.Safe, candidate binding and a
covered receiver from the checked snapshot. Further mutation requires a
new proof at the send. Lookup identity alone does not imply preservation
of name-observing bodies. See verification/flow for those obligations.

## Recovering precision after removal

Mutable.compactExact handles an arbitrary
normalized splice followed by a tail removal. When a gap exists, any
surviving position past the old end implies a surviving nil. Otherwise
only the remaining prefix matters. The decision avoids constructing the
gap even for index 10^12. It applies to the final array only. Earlier
observers and escaped aliases require their own checks.

recovery.rb compares 768 ordered MRI outcomes from the padded inputs of
1523 against both heap replay and the compact decision (172 eligible,
including 120 recovered, 328 empty, 268 incompatible). Two extra RHS
controls distinguish mutation from rebinding after saving the receiver.
Offsets are nonnegative. Equating repeated no-argument pop with one
tail removal assumes standard dispatch, ignored returns and no intervening
effects. Exceptions and allocation failure are outside this normal path.

## During iteration

Trace.lean checks finite normal runs of standard Array each, select and
find (without an ifnone callable). Each event gives normalized receiver
edits in order and predicate truth after those edits. A report pairs
ordered block arguments with ordered results, encoding find as a singleton.
The held object survives a find hit. Select reads the slot again and
uses nil when absent. Each returns the contents at exit. No later heap
observation is certified. The model ignores the final heap after a find hit.
The replay and relational semantics agree in both directions. Short and
extra event streams fail. gate checks exact supplied inventory equality,
absence of setup barriers and nonempty token evidence on the chosen
channel for every required path. An incompatible initial tail can be
removed before its first use. Trace.rename also needs Flow.Safe and
the link from the token to the edited site.

The required inventory must independently cover all feasible executions,
including effects of implicit sends, callbacks and escaped objects.
Unknown effects cannot be encoded as an empty list. This checker cannot
establish inventory coverage, event lowering, nominal identity, stable
dispatch, site coverage or agreement with MRI by itself. Nonlocal
control, divergence and exceptional exits need separate obligations.
trace.rb compares 192 concrete MRI reports using a first-iteration
mutation inside the condition. The counts for nonempty all-token
arguments/results are 70 both, 54 arguments only, 10 results only and
58 neither. Empty channels supply no positive evidence.

Callback.lean makes coverage an explicit relation in coveredRename.
For a truthy first find predicate, arbitraryHitRename quantifies over
all finite receiver edit sequences without enumerating them. It still
requires the incoming token, stable object class and dispatch, a normal
truthy return and the same site assumptions. No conclusion about the
post-state follows. An unconstrained predicate can miss. A no-argument
callback can replace the receiver via an instance variable, so even a
guaranteed truthy return does not suffice for select. callback.rb runs
ten concrete method-object controls for this distinction.

eraseFinal generalizes the hit rule to any prefix, preserving both
channels and failure of validation. The order and effects of prior
predicates remain significant. The rule never erases predicate truth.

resetReplay eliminates arbitrary preceding element edits on the same
receiver before a full replacement. For a normalized splice at zero,
eraseIff characterizes exact erasure of the prior sequence by a length
upper bound at write time. The bound is necessary for exact list
equality, not for type safety if a compatible suffix survives. A length
measured before evaluating arguments needs separate stability evidence.
Neither rule bypasses Op.barrier.

## Prior loop and overwritten prefix

Run `bash verification/mutable/prior.sh /absolute/path/to/receiver_paths.rb`
with the isolated 1522 source at 18125c6e (blob 20f06fab). The digest is
checked before loading. prior_inputs.rb takes entries through cases from
1522 prior_shop.rb (06c52f5b) and the registration, Harness and Once
definitions from 1526 retained.rb and timing.rb (9f328f09). Use only these
closed templates. The first loop iterates its original receiver even
after the local b changes. One delivery occurs just before or after the
first binding, with six modes including quiet. Both loops count against
20 steps. Neither baseline nor injected timeouts can supply evidence.

For each of 576 sources Ruby observes the second loop on MRI. The model
predicts its ordered contents as an original token prefix followed by
foreign appends. Only for this append-only grammar can lengths encode
that history. The driver passes the writes to the real YieldBuffer and
adds an experimental prefix replacement with one token, using widths
1, 3 and 20. The oracle uses a copy and is compared to a second MRI run with the edit inserted before the read;
the original programs do not contain it. The checker validates pre and
post masks at every position, lengths and interval endpoints. Sampling
is an executable Lean differential test (#eval); the theorems in
Interval.lean are kernel checked independently of the sample counts.
The test also drops a row and replaces the closed schedule with an
unknown one. Both must fail.

For 6912 paths the before/after foreign counts are 1602/1978, with
128 timeouts per side and 376 flips. Across all twelve paths per
source the synthetic overwrite permits 0/355/538 sources respectively.
Width 1 retains 1688 individual paths with compatible remaining tails.
The 20-step test cap does not imply a production array length bound.
Interval.allPaths requires a trusted complete inventory. Source parsing,
standard dispatch, alias provenance and closure of callback entry points
remain premises. This is an isolated interval API test, not a Writer run
or a reason to change the default or emit signatures.

The 19968 untruncated edited MRI sequences match the copy oracle.
argument.rb also tests 108 RHS and late writes through a direct alias
or a field retained before rebinding. The isolated 18125c6e lost?
predicate retained 38 compatible controls and withheld 34 compatible
and 36 incompatible ones. The tests exercise only the predicate, with
direct new sends treated as known. Reentry.lean proves that any fixed
width can fail even from a singleton if callbacks may append arbitrarily
often. A genuine replace discards those earlier contents. It says
nothing about callbacks that can still write after replacement.

## Arbitrary finite deliveries

poll_graph.rb adapts 1526 cdff8fa9 callback.rb through graph construction
only. poll.rb uses its Prism decoder and generator on 576 prior_shop
inputs with a bound a, bound b or live b callback. One poll precedes
each rebinding, one follows it. PollCheck.lean compares 1728 graphs
with the Ruby classifications, using the node sets but recomputing
both continuation and arbitrary additional firing from Lean transitions.

Poll.closed checks an inductive invariant. Every node needs every
successor. The quiet witness supplies a reachable normal exit. The
unsaturated transition system counts natural lengths; Poll.refine proves
simulation by the capped model. A saturated length cannot justify
a finite overwrite. A budget stop with no exit invalidates the graph.
For the append-only grammar a read consists of the initial compatible
prefix followed by one foreign cell per additional position. Under
this correspondence cleanExit proves the nonempty all-token result
of a prefix assignment, and renameExit additionally needs Flow.Safe
and the edited token-site mapping. Width zero here inserts a token
without removing any prior cells. Full replace is a separate operation.

The executable retained 253/253/297/319/638 graphs for widths
0/1/3/20 and replace respectively. These are conditional controls.
The prior loop alone has a 20-iteration limit in this experiment.
Closure of registrations and the absence of further entry points after
the final poll are explicit assumptions. The proof concerns finite
executions, including arbitrary finite repetitions at a poll. It does
not prove termination or guarantee that Ruby extraction found all
registrations. A retained callback that can fire after the edit requires
a separate check. No RBS is emitted here.

Late.lean extends the graph with a destination name and a possible final
poll, following 1526 f56cfb49. The retained counts over both destinations
are 1083/3456 before late delivery and 620/3456 with it. resetValues
quantifies over all finite counts. rejected proves a zero- or one-call
counterexample for each failed local rule at an actual exit. A missing
edge or budget cut is an evidence gap, not such a counterexample.

## Actual receiver guard evidence

Pass optional further receiver_paths.rb paths to prior.sh after 18125c6e.
repair.rb accepts b76586cc and aeeefc4c (SHA-256 pinned). For the five
1522 fefa1cac repair_shop patterns and one pop(0) control, it obtains
real Steep and Scarp call records and reads YieldBuffer at entry to
unsafe_iteration? via a forwarding observer. Both reports must agree.
It invokes the sealed methods on MRI with a recording consumer. The
fixture uses an external symbol and a direct-new nominal oracle.

Repair.lean independently lowers these fixed patterns. The positive
group is eligible, the mixed group with pop(0) loses eligibility, and
substituting the positive evidence or removing a row is rejected.
The compiled tests do not authenticate source provenance. Actual edit
coverage, source lowering and complete lookup chains remain premises.
The wrapper checks an isolated guard, not a full rename or Writer run.

## Escaped block result

collector.rb checks the loaded ActionDispatch::Response#body_parts
source against the collector shape and executes that method on 98
isolated streams. A deliberately restricted Prism grammar covers direct
literal yields and immediate operations on the returned accumulator.
A stored result is an escaped alias. After the call the driver appends
an external marker through that alias. The model permits *every* finite
sequence of later edits through an escape. Collector.tight shows exact
equivalence to nonempty token eligibility under all those continuations.
It excludes unrelated caller mutations. Without independent closure,
ordinary Array and stream dispatch and complete lowering, the shape
alone is insufficient. Unsupported callbacks, interpolation, branches
and extra sends are rejected. No body is marked reviewed.

Of 51 accepted cases, 33 start with a non-String delivery. Six of the
47 withheld cases are initially nonempty String sequences that change
through an escape. These are generated stream tests on the shop lock,
not measurements of real application recovery.

## Deriving the width

Width.least characterizes the least finite width accepted by a complete
submitted graph. This is relative to the graph. Spurious states may
restrict it further. PollCheck validates the derived width and its
predecessor. widths.rb feeds distinct exit pairs back through the
real 18125c6e YieldBuffer with both widths. Lean checks both masks
and the expected eligibility of each result. There are 253 graphs
requiring zero removals, 22 each requiring two, three and four, 319
without a certified finite width and 1090 with incomplete execution.
No bound is inferred from the machine's saturation value.

## Observer control

repair.rb repeats each guard with fresh AST and isolated call records
without instrumentation, with the original getter-based capture and
with bound field reads. It compares all fields of Parameters::Call.
The real buffers agree in all 24 pairs across two backends, two peers
and six cases. A separate synthetic singleton floor getter marks the
buffer unknown. The original observer then changes 20 of 24 verdicts,
while the bound reader agrees with unobserved execution throughout.
The bound reader is used for certificates. This control assumes trusted
runtime primitives and ordinary internal arrays, integer endpoints
and hashes. It is not a general noninterference proof.

## Reachability and lower bounds

Lift.lean checks nodes in discovery order, allowing only the root or a
successor of a previously reached node. Together with closure this
eliminates both forged exits and missing transitions. liftRun constructs
an execution at natural lengths for each reachable projected node.
PollCheck compares each header to an independent decoding of its row
number. Source-to-parameter correspondence remains outside Lean.

Poll.smaller supplies a reachable bad exit for every smaller finite
width when the computed minimum exists. The proof is in Pump.lean.
The Lean namespace is Mutable.Interval.Poll. For the 319 complete
graphs with no finite minimum, a saturated poll can fire repeatedly
without changing its projection. A resume path leads to an exit that
reads the very same receiver. Poll.defeat constructs a bad execution
for every finite prefix width via that certificate. The separate MRI
control pump.rb checks a width of 100 with zero calls and then 101
appends at the first poll on every such graph. All 319 change from
compatible to mixed. These lower bounds concern this append-only
model. They do not say that arbitrary real callbacks can be repeated.

Poll.realCut requires a reachable unfinished twentieth step in every
cut graph. Contents.lean gives a two-array execution relation that
materializes foreign appends from receiver length deltas. readBack
links those contents to the overwrite model. For every complete graph
with checked closure, ordered reachability, quiet witness and (when
necessary) a repeatable cycle, exactGate proves eligibility equivalent
to nonempty all-token output on every normal exit, for every finite
width. The 638 complete inputs meet the executable checks. The
remaining 1090 have cut witnesses and are outside the equivalence.
The per-input graph runs use Lean's executable checker. The kernel
proof is the general theorem, not 1728 individual proof terms.

## Independent MRI reproduction

Run `ruby verification/mutable/live.rb` from the repository root, or
concatenate prior_inputs.rb and live.rb, in that order, to run a
standalone file. It needs only Ruby and digest. It writes into the
source method immediately before the read, invokes the saved callback
zero or one more time, and compares ordered results to a copy oracle.
The 20-step limit applies to the prior loop only. Each strategy samples
four concrete schedules per registration (6912 runs per side), unlike
the arbitrary-schedule graph check. A successful sample never certifies
all schedules. The digest covers the output order and all outcomes.

Exposure.lean covers any later finite number of callback deliveries.
Poll.exposure characterizes universal eligibility by the original
width gate and separation of callback target from the read array at
every reachable exit. In this inventory all 319 graphs supporting
some finite width are disjoint, and none of the other 319 complete
graphs are. This coincidence is not assumed by the theorem. live.rb
also compares observed aliasing against those graph results when
given the widths and apart.log files by prior.sh.

## Dominating edits

Run the full suite with the five isolated 1522 receiver_paths.rb files
outside the repository load path (replace each placeholder with its path).

```sh
OUTER_BEFORE=/path/b0ba5657.rb OUTER_AFTER=/path/99553da4.rb \
  bash verification/mutable/prior.sh /path/18125c6e.rb /path/b76586cc.rb /path/aeeefc4c.rb
```

outer.rb uses the 96 nested templates from 99553da4. With a truthy
outside argument the MRI fixture visits the read once. Both backends
feed their calls into the isolated guards. Of 96 controls 72 earlier
positive reports conflict with the independent lowering. The fixed
guard retains 24 and rejects the 72. A second group puts a fresh
replace directly before the nested read. A third moves it immediately
outside the wrapper. With ordinary internal arrays and no escaping
iterator, Outer.repair proves the unconditional reset rule for any
barrier-free setup sequence. An unknown iterator can use the block
result to replace each on that array. It flips all 24 escape cases in
each group. Outer.closedOnly conservatively keeps this barrier even
after replacement. For the other 72 templates the guard retained
54 with the inner reset and 72 with the outer one. The 18 differences
involve a single-iteration block and a multi-statement body. This test
does not license moving expressions in arbitrary Ruby code.

Once.lean and once.rb isolate the 18 additional conditional candidates.
The Prism decoder only accepts a single literal iteration, fixed binders
and an unconditional literal replacement immediately before the read.
The ordinary-dispatch premise defaults to false. Changing the iteration
count, adding a send, changing construction or inserting a later write
rejects all 72 mutations of these templates. A single visit only justifies
processing this straight-line prefix. No application code is reordered.

Missing.lean distinguishes equal lookup failure from equal failure
observations. Under ordinary missing-method behavior, the attempted
selector remains observable. Flow.Good prevents an unresolved send
from being edited. The theorem preserves target identity or the name
of a failed send, not arbitrary Ruby exception messages, backtraces
or reflection. outer.rb also executes both hypothetical programs on
the 96 original inputs. It records 48 foreign target collisions, 24
changed NoMethodError names and 24 equal results. The current guard
only retains the 24 equal controls.

## Stored return or replayed cell

Supply DELIVERY_DIR (1526 df15bafd directory with experiment.rb,
proof.rb and paths.rb) and RESULT_GRAPH (1522 result_graph.rb blob
a8d1f64a) to prior.sh. delivery.rb verifies all four Git blob ids
and runs the closed fixture with the shop bundle. The decoder maps
each source-template index to a plan independently of the peer's
target, depth, phase and count report. It also compares the ordered
MRI tags. The 864 direct controls and 864 Rails try! controls must
produce identical projections before sharing kernel checks. Empty
facts and frame access cannot authorize a peer decision.

Delivery.accepted validates this projection under closed, standard
dispatch. Source-to-plan correspondence, source offsets, method
identity and the lack of unreported effects are external obligations.
A later write to a saved result targets the old receiver; replay of
the same block reads the current cell. A write to the enclosing
container has a different effect from a write to its first element.

DeliveryInventory.lean validates the ordered required alternatives for
a receiver. Across the 48 callers, 26 satisfy all 18 tested timing,
projection and multiplicity combinations. Missing rows, changed order
or absent closure reject the group. Repeat.lean proves an unbounded
criterion within the same grammar. A value is protected for every
append count (including zero), timing and projection when the producer
returns a copy, returns no array or targets only the old object after
rebinding. Otherwise a single replay and unwrap witnesses failure.
This assumes one invocation of the producer and no access to the frame.
It places no limit on the number of subsequent appends in that action.

If forward.rb and epochs.rb from 1526 40f7b381 are available alongside
paths.rb, delivery.rb runs the four Rails forwarding modes on all 48
callers. Epoch.indistinguishable refutes using endpoint equality alone.
Epoch.robust permits 24 callers only when possible effects are limited
to the four modeled alternatives. Unknown changes remain unsupported.

Lifetime.lean distinguishes an object reference from the current local
cell. Under the two-register semantics, fresh rebinding is necessary
and sufficient to survive arbitrary edits through the old reference
before and after the optional pop and append. One late write via a
newly captured alias of the current cell defeats every such sequence.
The Ruby control saves either the original object or the block itself
and writes after returning to the caller. It compares final sequences
across 192 runs of each and try!(:each). Neither proof turns observed
method identity into a guarantee of interval stability.

## End-to-end closed-unit controls

Set CLOSED_UNIT to the root of the standalone 1526 22311dc4 tree
(comment e9cf4dc7). transfer.rb checks the blobs before running
ClosedUnit with and without the explicit entry premises. It checks
192 units and compares ordered outcomes from isolated observers with
the two-register replay. Transfer.exact connects retention to equality
of lookup observations in this concrete two-class model, including a
missing selector. It requires nonempty evidence and no barrier.
The fixture gives Ticket a single stamp definition and Feed separate
stamp and mark definitions. The observer substitution is a fixture
assumption. It is not a theorem about arbitrary consumer bodies.

Run the peer's verification/dispatch/late/checkers.rb separately with
Steep and Scarp on PATH. The isolated trial recorded 3168 call sites
in all three runs and 0, 142 and 192 typed stamp calls. Zero diagnostics
in every run did not preclude 50 changed outcomes on forced edits.
These runs do not apply production Writer changes or authorize edits.

## Repeated entry and lexical dispatch

revisit.rb compares ordinary wrappers, two and four deliveries via
refinement, and a redo pair. Add ONCE_PEER (1522 bf36fee3 blob
df9dd000) to prior.sh to observe the local lost? predicate. The
unconditional reset before each read yields a token at every entry
under ordinary reset and reader semantics, including repeated entries.
The 24 reset cases agree. Without the reset, 18 of 24 runs include
another type. The isolated guard misses the 12 refined repeats.

The last controls keep 1.times ordinary and instead refine Array
replace to return self unchanged or each to yield an external value.
Global method snapshots agree and the local predicate admits all
three, yet only the ordinary case has the expected output. The theorem
requires trusted inner operations and an effect-free interval between
them. This cannot justify treating an arbitrary refinement as safe.

Inner.lean treats the reset and read candidates independently of
global method samples. With a complete set of standard and no-op
reset alternatives and standard reading, an already clean array stays
eligible. A possible foreign-yield implementation of each defeats
every incoming element type in this model. Unknown candidate coverage
is rejected. With ONCE_PEER the suite also runs inner.rb on actual
checker calls. Both isolated guards keep all six cases despite three
incompatible MRI streams. Lexical.decode extracts the effects and
input classes from Prism only under an explicit isolated-unit premise
and exact whole-source reconstruction. It rejects 36 source mutations
and six missing isolation facts. This leaves the loader, primitive
semantics, caller argument class and absence of external hooks trusted.

Twice.lean checks all single and paired entries for a fixed array,
a fixed appended list and a complete nonempty set of lookup alternatives.
The theorem quantifies over every finite sequence of these alternatives.
Each read must be nonempty and entirely token-valued. A changing tail
can first fail on entry three. A fixed prefix of observed runs cannot
certify the effect set or the fixed tail.
