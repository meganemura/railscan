# Conditional call and rename certificates

From the repository root run `bash verification/flow/check.sh` with Lean
4.36 and the verifier bundle. The first line names the temporary output
directory. For the nine additional cases pass the directory containing
the original flow.rb and cases.rb from 1526 comment 8dd75132 (28f88527)
as the single argument. The reader checks both file hashes. No application
code or project edits are needed. This experiment emits no production RBS.

## What is established

* Minimality.lean is 1522 c22e22bb, blob 80c98c63, unchanged. Positive
  support ranks plus closure characterize exactly the supplied union
  graph. The proof says nothing about which Ruby calls supplied it.
* Flow.exactTable composes that theorem with invocation rules for the
  two private calls in 1522 4309b2a6. Slots retain the again flag.
  An outsider entering carry with false cannot flow to visit but can
  reach stamp. Represent unknown input by all possible tags, including
  outsider. An empty set cannot justify the edit.
* Cycle.exactCycle checks genuinely cyclic calls with a shared immutable
  flag at any finite depth. Cycle.upper allows extra inputs and edges.
  This preserves inclusion but can cause false refusals. Cycle.visitOnly
  concerns a send inside visit, not the stamp in the original carry.
* Flow.Safe checks an independently enumerated family of lookup chains,
  including unedited calls of the new name. The edit preserves resolved
  identities for all events. Flow.simulation gives equal state at every
  fuel bound for a common name-insensitive step and common event chooser.
  Name.safeStamp separately proves return preservation in a pure fragment.
  Name observation in either live branch blocks that rule. The Ruby probe
  demonstrates why unchanged definition identity alone is insufficient.
* Reach.lean is the unmodified 1526 28f88527 Horn theorem. Sequence.compile
  emits rules for entry and normal completion from ordered child calls.
  Sequence.sound and complete prove equivalence to the inductive Event
  model. A child reached from elsewhere does not prove this occurrence
  fires. Peer replay checks the exact generated rules, rank support and
  per-occurrence enablement. Its sequence and rank data share a producer.
  They do not independently prove coverage of the Ruby source.
* Inventory.derive binds the inventory to an application declaration.
  Sequence.conditional replaces the semantic dead-path assumption with
  a checked absence proof and a correspondence obligation for actual
  sends. In the synthetic example, changing a looping predecessor to
  one that returns invalidates the exclusion, even with refreshed ranks.

## Wire input and remaining assumptions

Run `bundle exec ruby verification/flow/wire.rb INPUTS PROPOSAL RBS`
and send stdout to a Lean file. Use the check script's output directory
as LEAN_PATH. parent.json and independent.json differ by the child.
With the same parent-only.json and candidate.rbs, the second compilation
must fail. Both paths have literal writes. The independent array must be
trusted separately from the two proposed lists. Every path has a unique
site identifier binding root, entry and branch. Include both file
digests, byte intervals [start,end), evaluation context and reach status.
The adapter is confined to known_hash. Rows are ordered and carry the
exact list of obligations from Permit.required. They express conditional
demands. The CLI checks the inventory layer only. It cannot attest facts
or eliminate DeadSound on its own. The separate Sequence layer also needs
a frame and ordered prefix per origin, program, roots and ranks.

Complete caller inventory, correct lexical and evaluation bindings, guard
selection, external inputs, alias and singleton dispatch, source mapping,
state preservation, no hidden callbacks, resource semantics and RBS
decoding remain external. For rename also require a complete affected
site set, faithful pre/post edit chains and definition identities, valid
source edits and no unmodeled observations such as reflection, backtraces
or callbacks on method definition. Exceptions, divergence and nonlocal
exits cannot be treated as normal completion. A finite proof of absence
requires a sound over-approximation, never just a missing observation.
The public Rails permit contract is a hypothesis about eligible normal
sends. It provides no key type. The real twelve controls remain on hold.

Order.sound checks the proposed frame and ordered prefix against a
separately supplied Site list. The zero-based index is the number of
earlier child calls before this observation, including repeated calls.
This is distinct from a byte offset. The inventory producer must bind
each source interval and context to that index independently. The
counterexample moves a send across a nonreturning call while retaining
the same frame. The previous conditional theorem remains valid because
its mapped premise fails. The new checker rejects the mismatched prefix
before relying on semantic correspondence of the independent inventory.

The shop.json replay uses the 1526 contribution in 1524 comment 3155b7f0.
All four sources have unknown reachability. The original and reduced
proposals both fail. Gaps.lean isolates the exact missing source and
proves that it suffices for refusal regardless of the other evidence.
The two-root positive and changed-helper or changed-setter negatives
are hypothetical only. Their statuses are never stored as observations.

## Receiver occurrences

Pass a second directory to check.sh with the pinned flow.rb and
observer.rb from 1526 53966d94. Keep the first argument at 28f88527.
The adapter uses the five stamp.rb and eight safe_cases.rb templates.
It reconstructs the ordered children of each carry frame from its tuple
and verifies the emitted Horn rules and ranks. Observer.exactSend and
exactVerdict derive which receivers are actually used in that model.
Nil is skipped only at safe navigation. False and unknown external tags
remain vetoes. A case with no live send cannot justify an edit.

Observer.stamp separately requires a complete occurrence inventory,
a binding to all affected lookup sites, the pre/post lookup certificate
and a stable expression. The peer frame enumeration, argument tuples,
ordinary construction, stable reads, callback absence and source to
model correspondence remain premises. The optional replay checks cases
against their model, without writing any Ruby application or signature.

## Closed nullable control

GuardedProjection.lean is the unchanged 1522 2e0614c0 file (585a0f81).
Boundary.least describes the least upper bound that covers inputs and
passes both unguarded transfers. This is a different property from exact
inference. In the bypass case the exact visit input excludes nil, but
every such pair must include nil at visit. The counterexample in Boundary
shows why extending the input is not justified by inclusion alone.

Expanded.nullableVisit checks the extra direct input under the sealed
fixture semantics. It depends on the leaf being precisely the nil-safe
send, the visit body forwarding to carry with false, and stamp returning
1 normally on the exact Token. Removing safe navigation invalidates the
normal-result proof. No reliance on runtime success is needed for this
model theorem. No conclusion follows about Ruby subclasses, overwritten
methods or a changed body.

Run `TYDY=/path/to/tydy bundle exec ruby verification/flow/expanded_probe.rb`
from the repository root. This isolated comparison uses a synthetic RBS
skeleton with the original untyped results and control parameter. Only
the visit input differs. The test first requires both checkers to report
the argument mismatch for the exact pair, then requires both to accept
the separately justified nullable pair. A strict rename in a temporary
directory must change exactly the definition, call and RBS selector.
The proof does not certify the Ruby frontend, declaration parser, checker
fixed point or all behavior of the refactoring tool. No signature from
this control should be fed back into a minimum-solution certificate.

With TYDY set, check.sh also runs the isolated probe with --seal.
Seal.lean compares both source and RBS before and after editing with
the exact supported ASCII texts. Both the proposed edit and actual
output must match. The model-to-Ruby relation is an explicit hypothesis
for each version. This check does not certify general Ruby parsing or
method lookup. A mutation that only fails on a direct nil call has the
same original entry results. The preflight rejects it, a different
visit signature, a removed navigation guard and a stale declaration.

## Append-only yield safety

Yield.everyYield proves the invariant for any finite number of iterations.
Heap identities stand for fresh arrays. Copies keep identity, rebinding
changes the local, and appends can occur through aliases before iteration
or inside the body. Lower bounds rule out impossible length equalities.
Only unconditional pushes increase the lower bound. The initial heap in
prepared is specific to the synthetic single-element controls. Mixed
literals must not be given that heap. The proof assumes ordinary Array
operations, stable references, no other modifications or hidden effects,
an observer that cannot mutate the heap and complete resolution of aliases.
It does not prove termination, the AST translation or a product fix.
The 600 generated comparisons test two selectors on the yielded objects.
They are not 600 actual refactorings or independent proofs of extraction.

Setup.lean takes two local registers, two initial literal lists and
arbitrarily many fresh allocations, alias copies and pre-loop pushes.
The loop grammar permits pushes with optional length tests and forbids
rebinding. The Lean interpreter computes identities, resolves both
guard and destination and checks the selected array contents. Fresh
allocation cannot overwrite a retained alias. The test emits 600 source
operation sequences as well as the 110 normalized cases. The Ruby AST
to operation mapping is still outside this proof. Empty arrays have
vacuous yield safety and do not demonstrate a reachable rename target.
