# Conditional return equations

This experiment reads a single plain Ruby class and the calls from scarp
for the same source. It emits no application signatures. The fixture
test writes candidate declarations only in its own temporary directory.

Each slot has normal values, dependencies and missing premises.
A normal value follows a finite path to a literal. For a finite graph
of union equations, all slots in a strongly connected component reach
the same literals and gaps. Processing components in dependency order
therefore computes the least sets of reachable evidence. Each gap
blocks all its consumers. A component with no exit has no grounded
result and stays unresolved. No termination claim follows from a cycle.
Rebuild from fresh evidence on every change, including a definition
removed from a previously grounded cycle.

The Ruby front end allocates separate slots for truthy and falsey
arguments. A method has one required argument. A supported test only
reads that argument. A supported call passes the same local unchanged.
Ruby treats only nil and false as falsey. Each public result joins both
contexts, including the one no observed caller supplied. The comparison
mode without splitting can admit unreachable values and is unsuitable
for signatures. The checker may also lose the correlation when checking
a candidate, so passing the graph alone is insufficient.

The caller must establish the effective target of every send on every
receiver. The closed list in the test is an assumption of an isolated
fixture. A matching checker declaration does not establish that list.
An instance override, prepend, missing source or stale call record can
invalidate it. Never populate it from method names alone. Results are
conditional on the exact source, call records and dispatch assumptions
used for the run. No application-wide dispatch certificate exists here.

Run from the project root with scarp on PATH.

~~~sh
bundle exec ruby -Iverification/inference -e 'require "normal_values_test"; require "result_graph_test"'
bundle exec ruby verification/inference/benchmark.rb sweep 1500
bundle exec ruby verification/inference/benchmark.rb scc 1500
~~~

The benchmark is an adversarially ordered ring with one seed. It times
solving only. Both implementations must return the same value at every
slot. The reference sweep has no provision for open inputs. The graph
traversals are linear in vertices and edges, but propagating many
distinct gaps across a long DAG can require quadratic space.

## Proposals and obligations

`DispatchGraph` consumes normal-exit terms keyed by definition and digest.
Use a separate index of required targets for each call site. A proposal
uses the supplied edges. The second solve carries missing, unstable or
unexpected witnesses through the same components. Only a single agreed
value with no remaining obligations passes this check. The result is
conditional on the extractor and on the independent domain and stability
premises. A correct value at every supplied target says nothing about a
target that was never listed. No result here authorizes an RBS edit.

The optional audit uses the experimental normal-exit extractor in the
same checkout. Supply its path as the third argument. The audit never
grants dispatch completeness for lexical matches. Root counts describe
overlapping paths, not independent gains.

~~~sh
bundle exec ruby verification/inference/dispatch_graph_test.rb
bundle exec ruby verification/inference/dispatch_audit.rb tmp/cache test/fixture/shop/Gemfile.lock verification/returns/exit_equations.rb
~~~

## Partial information at normal exits

`TruthFlow` carries ordinary results separately from explicit returns.
An unknown value has three possibilities, nil, false and an arbitrary
truthy object. Thus `x && nil` has a falsey result even when nothing
is known about x. The result of `!x` remains unknown because Ruby can
dispatch it to a user method. Unsupported control flow is opaque or
refused. This source analysis proposes candidates only.

Run from the checkout with a fresh verified shop cache and MRI with
`compile_parsey`. The optional fourth argument to the audit is the
path to the normal-exit extractor, to exclude its existing results.
Keep both extractors in the same checkout.

~~~sh
d=verification/inference
lock=test/fixture/shop/Gemfile.lock
bundle exec ruby "$d/truth_audit.rb" tmp/cache "$lock" >tmp/strings.json
bundle exec ruby "$d/string_certificates.rb" tmp/cache "$lock" tmp/strings.json
bundle exec ruby "$d/shop_strings.rb" tmp/cache tmp/strings.json >tmp/observed.json
bundle exec ruby -e 'Dir["verification/inference/*_test.rb"].sort.each { require_relative _1 }'
~~~

The replay reopens the locked bytes and checks the definition key,
digest, span, result and every proposed exit. It recompiles the file
with MRI parse.y and matches a method by name and exact source span.
Its Lean input includes every instruction, including label boundaries.
The theorem proves that every ordinary return reached in the abstract
machine sees a string. It gives no termination guarantee. Neither the
original expression nor the value supplied to interpolation is assumed
to have type String.

Trusted premises include the archive and syntax readers, the correspondence
between the compiler and the selected definition, instruction decoding,
and ordinary MRI control flow. Fallthrough after a string literal load
or string concatenation produces a string. Jumps enter at labels.
Other fallthroughs can put any value on the stack. No injected returns,
tracing changes, hidden transfers, or native interference are modeled.
Catch tables and explicit throw instructions are refused. No source
analysis here establishes which body a receiver will execute.

The shop probe verifies the candidates again and boots only a temporary
copy with an in-memory database. It compares a first observation with
another after eager loading. A method can change even when its source
location does not, so the probe examines live instructions too. A later
override or new receiver can invalidate an observation. Compare the
identities of the methods, not just the sizes of the sets. Neither
snapshot authorizes a generated signature.

## Revoking evidence

`IncrementalGraph#replace` accepts a complete change journal with explicit
deletions. For a new whole input, use `reconcile` so that missing rows
expire. Both require all changes in a transaction, including changes
to the required dispatch sets. A partial list of changed files without
their revoked facts is not a journal.

Rebuild the old reverse closure of every changed key, including references
to missing keys. A path from an unaffected key into that region would
have a first changed key, and its prefix would be an old reverse path.
Thus each reused boundary answer is independent of the rebuilt region.
No answer from inside the region seeds the solver. In particular, a
component can split, lose its last seed, or merge with its former callers.

The optional benchmark expects the same extractor as the dispatch audit.
It times updates without extraction and checks every answer, including
all gaps, after each edit. The cohort comparison accepts the JSON from a
finite receiver lookup audit. A matching body supplies no closure proof.

~~~sh
d=verification/inference
bundle exec ruby "$d/retraction_benchmark.rb" tmp/cache test/fixture/shop/Gemfile.lock verification/returns/exit_equations.rb
bundle exec ruby "$d/cohort_overlap.rb" tmp/dispatch.json tmp/cohort.json
bundle exec ruby "$d/association_counterexample.rb"
bundle exec ruby "$d/short_circuit_audit.rb" tmp/cache test/fixture/shop/Gemfile.lock
~~~

Append `locals` to the short circuit audit to isolate the contribution
of local assignments, conditional stores and guards. These are candidate
results under ordinary Ruby execution with no reflective access to the
frame (including aliased binding and trace callbacks). Unknown calls may
return anything. Captured writers disable local tracking for that method.

Run `bundle exec ruby verification/inference/snapshot_replay.rb tmp/cache tmp/truth-audit.json`
to check the eager load transition against a third observation. This
checks the dependency solver on independently read method evidence.
Concurrent changes can invalidate a read and are outside this experiment.

To replay the assignment and forwarding controls on the shop fixture:

~~~sh
d=verification/inference
bundle exec ruby "$d/writer_replay.rb" tmp/cache > tmp/writers.json
bundle exec ruby "$d/forward_audit.rb" tmp/writers.json
lean "$d/SavedResult.lean"
~~~

The Lean statements concern stack operations and coverage assumptions.
Extraction and the MRI instruction semantics remain outside those proofs.
The forward audit gives each wrapper a hypothetical String input. A
complete stable observed group is only a positive control. Neither a
live snapshot nor the shared spelling of a method proves coverage.

For an end-to-end reference check on generated Ruby, run
`bundle exec ruby verification/inference/projection_refs.rb ../tydy`.
This asks for both owners of a shared spelling and compares the planned
references with executions of the fixed fixture. No rename is written.
The unsafe control deliberately exports a polymorphic result despite
unknown branches. The guarded control requires independent evidence
for every argument alternative in a closed set of calls. Only the
fixture's own constructors are certified here. Never use checker
agreement alone to certify that its union includes all runtime values.
