# Conditional application RBS replay

This is an independent research check on the 1524 branch from e10891b5.
It emits no user signatures. Use Ruby 3.4.8, Lean 4.36, the repository and
shop bundles, and the isolated gems specified by the sites README.
Use trusted copies of the following inputs under the repository root.

* ONE holds RouteCall.lean and route_shop.rb from 1523 comment
  7f4c15cf-bece-4e09-a409-3c59ac5bc6c9 (185e8f55).
* FOUR is verification/dispatch/sites from 1526 comment
  7eb6e5ee-8da6-4969-a59a-70d25f64e6a0 (01591d36). Apply that diff in
  an empty directory, including tmp/two/result_graph.rb from 1522.
* FIVE is verification/research/rails_axioms from 09c0155f.
* LB is a clean copy of 264d5897677300c3bea944ac4e6aa5fa54bf1d62.
  Only the isolated reviewed-by-hash fixture slices in FOUR run with
  SQLite in memory and a substitute Story. No target boot or app DB.

Run from the repository root with gems on GEM_PATH.

    bash verification/app_rbs/run.sh "$ONE" "$FOUR" "$FIVE" "$LB"

The output directory contains the actual overlay generated in an empty
syntax module, the two candidate fragments, trial results and Lean inputs.
checkers.rb transplants only create into a synthetic class. Types tested
are argument types at consume. The generic fallback must stay untyped.
The two positive cases are comparisons under assumed stock construction,
resolved trait and overrides, normal save with an initial key, stable
callbacks, and no external effects. Even the limited signature permits
arbitrary keyword arguments. Its entire input domain is **not** certified.
The negative ID case concerns the interpretation of model guarantees,
not Ruby class membership. A deleted object is still a Domain.

Certificate.lean checks an abstract effect summary, calls the RouteCall
theorem on actual receivers under its API premise, and uses the union
certificate for alternative return origins. Replay.lean checks the exact
restricted rendering of each compared overload. Flow.Safe compares stable
definition IDs and requires coverage of unedited sends. IDs, lookup chains,
scope completeness and behavior under a stable ID are external obligations.
The comparison maps model and singleton observations to synthetic IDs.
An absent public method is modeled as absent only in this projection.
No observation supplies the complete scope. The intentionally closed
control in Cases.lean is counterfactual. Neither successful executions
nor the five-site comparison certify a whole application rename.

Withdraw.lean proves exact propagation for a topologically indexed
dependency certificate. The executable checks the supplied gap sets,
including changes to multiple facts via the current theorem. Cycles in
this format require a different witness. The pinned graph and its reported
sensitivity are compared by graph.rb. Missing edges outside that graph,
JSON translation, RBS parsing, Ruby facts, lexical resolution, stock
method behavior, and the interpreter executing the checker remain trusted.
Digests bind fixtures only. An application revision must reconstruct the
inventory, effects and both lookup snapshots before using a new claim.

## Keyword lifetime

The second round is a negative control. A caller can supply a genuine
String with a singleton strip method. During Domain#selector= it registers
a temporary after_create handler that clears the key and removes itself.
transient.rb checks identical callback filters and method snapshots before
and after. The last round removes arbitrary keywords as well as blocks.
It retains only the known trait control and is still conditional on the
factory and API premises. The experiment does not install the overload.

literals.rb separately reads the five origin slices from the pinned site
inventory. Literal arguments are a necessary input filter only. Accepted
fields and traits do not certify their setters. Returns.lean proves the
postcondition for each normal return under the explicit Normal contract.
It cannot turn the observations into that contract or rule out mutations
between return and use.

## Actual shop output

Run the shop smoke procedure in the repository skill. Apply 1523 comment
f0669bfb-09e0-49b5-adad-93134d01bb86 in an empty FINDER directory and
save the Ruby block of its bbca0765 comment as tmp/driver.rb there.

    bash verification/app_rbs/shop.sh "$out" "$smoke/portable/checked" "$FINDER"

Here out is the first output line of run.sh. The script reads the actual
models.rbs with RBS::Parser, matches the source bytes to two independent
sets of caller facts and kernel-checks six selected member rows. A class
reopening with another direct definition of the same name does not count
as a singleton set of rows. RBS aliasing, mixins, interpretation of the
parameter grammar and extraction of the member set remain external.
The route postcondition is conditional on the API and the entire path
executing on matching receivers. Neither the sample nor the generated
signature certifies those facts. The other five members remain untyped.
The finder controls reject the intermediate model premise, including
when both calls happen to return nil. They do not refute an independent
proof about the final result.

## Downstream key read

Use a separate archive of main ea8278c2e21e3fa051f814ee2a3b51e81cdce55a,
both locked bundles and FIVE as above. Run from this research checkout.

    bash verification/app_rbs/shipment.sh "$MAIN" "$FIVE"

This uses the shop's own Tracking::Shipment, a local shipment factory
and a synthetic caller. Runtime and checker inputs share the same four
expressions. The runtime uses a recording subclass and an in-memory DB.
An added after_find callback supplies the second context. It is not
part of the shop. Checkers read the original model declarations in a
temporary copy with those same caller expressions, not regenerated
callback facts. The control deliberately tests reusing a declaration
under changed semantics. Types are observed at consume via the checker
APIs. This is not a diagnostic count or a Writer edit test.

Each backend gives the following inconsistent type/value pairs out
of four calls in two contexts. A held type makes no claim.

| Temporary signature variant | Inconsistent | Held |
| --- | ---: | ---: |
| Fixture | 1 | 6 |
| Strategy overlay | 5 | 0 |
| Restrict create | 1 | 4 |
| Intersect with _Unsaved | 2 | 0 |
| Hold block results and class find_by! | 0 | 6 |

The last round keeps the two ordinary block-free reads. It is not a
general recommendation to suppress find_by! or a proof of a block-free
factory. A callback could invalidate even those reads. Key.exact proves
exact acceptance on all explicitly supplied reader worlds. It requires
a non-null witness and withholds any type for unbounded dispatch.
No real application is assigned the fixture's closed set of worlds.

## Conditional Writer experiment

Apply 1526 comments 68bc304c-aeca-42d2-875b-4dd3b4bb0d03 and
6458e9ef-2cf8-4b64-bc4f-3a5454f3d7eb in order in an empty directory.
NORMAL denotes its verification/dispatch/normal directory. Use a clean
MAIN archive as in shipment.sh with both locked bundles. The predicate
script copies the shop into a fresh temporary directory before loading
the development schema there. Use a local Ruby setup with those bundles
on GEM_PATH. The original application is not opened.

    bash verification/app_rbs/predicate.sh "$MAIN" "$NORMAL" "$ONE"
    bash verification/app_rbs/direct.sh "$predicate_out" "$NORMAL" "$LB"

predicate_out is the first output line of predicate.sh. This time body
inference is on. Three DeliveryStatus members already have inferred
types. The peer Writer changes only delivered? in a separate directory.
The certificate checks the caller, vendor body, lock, configuration,
base and conditional RBS, then proves the conditional bool projection
and a model counterexample for each of thirteen individual withdrawals.
The declared effects and coverage have not been independently proved.
The peer runtime counterexamples show the danger of removing those
premises. No claim about the other three members follows from this check.

Direct.lean separately checks the byte slices of the six static wrapper
plans. The plan and source hashes are test anchors. exactNormal proves
the normal range in the public finder model, which allows both hits and
misses. A miss in that model cannot establish the reachability of a real
database state. No new declaration is installed. The six rows all remain
conditional, and their filenames and parent owners are fixture inputs.
