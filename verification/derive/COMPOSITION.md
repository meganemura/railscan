# Conditional RBS replay on shop

Run from the research checkout with both locked bundles and Lean on PATH.
Use a clean shop from setup.sh, the directory produced by dsl_matrix.sh
at 8be33fb4, main 6e7e4fa4 and the same 1522 flow_audit.rb as that run.
The root is disposable. The Rails observation requires an in-memory test DB.

```sh
f=verification/derive
bash "$f/compose.sh" "$shop" "$matrix" "$main" "$audit" "$out"
ruby "$f/compose_strip.rb" "$shop" "$matrix/parents" "$out/checked" "$out/erasure"
ruby "$f/compose_replay.rb" "$shop" "$matrix/parents" "$out/checked"
lean --run "$f/Composition.lean" check "$out/checked/batch.json"
```

The first boolean must be true and the seven mutated submissions false.
The negative controls cover an old Money result, missing/reordered/duplicated
positions, both nil exits removed, just one removed and the whole proof
removed while retaining the derived rule. The last three keep the same RBS.
To replay a withdrawal, supply the same key separately, e.g.
`ruby "$f/compose_replay.rb" "$shop" "$matrix/parents" "$out/lostcast" cast`.

## Interpretation

The current extractor is fixture-specific. It requires the two registered
fields, exact supported method bodies, input profiles and association shape.
A mismatch aborts the run. Never reuse the prior directory on failure.
The manifest enumerates the submitted 81 methods. Of their 136 slots,
seven results are checked by the new rules. The other 129, including nine
void results, are imported as premises. The two registered readers and
the test helper result are tracked separately. The filename hashes cover
all input and output RBS. They establish reproducibility against supplied
inputs, without establishing the authenticity of those inputs.

Lean reconstructs paths from rule tags and checks ordered slot equality.
The Ruby side must bind those tags, inputs, ownership, unchanged sources,
and the parsed output locations to the intended program. A standalone
certificate cannot authenticate its own imports. Replay from trusted
inputs before interpreting any result. The model assumes ordinary Money
construction, nil and case dispatch, integer cents, normal conversion,
non-null persisted SKU, standard ungrouped association queries and array
concatenation. The exception bit tracks nil.cents only. It does not assert
termination or absence of other exceptions. The protocol view strengthens
the String cast postcondition separately. The general view keeps the
ordinary overload. Neither view authorizes a rename or product adoption.

The sum and maximum rules distinguish actual SQL rows, empty SQL and
Rails none. Only the two matching ungrouped association bodies are used.
Grouping returns hashes and is outside the scalar rule. In-memory reader
withdrawal leaves SQL intact. Withdrawing the deserializer removes both.
Run sql_check.rb on the output directory for twelve branch mutations.

## Independent normal string results

After compose.sh run the following against the same clean source and focused view.

```sh
bash "$f/string_replay.sh" "$shop" "$out" "$matrix/focus" "$main" "$audit" "$new_output"
```

This second view is separate from the first batch. The string builder
returns String on normal completion. It says nothing about the types of
messages inside an interpolation and cannot restore their dispatch or
exception evidence. The fragment extractor rejects early return, nested
blocks and non-whitelisted syntax. Its correspondence to Ruby and standard
interpolation are assumptions. The independent projection keeps the
original path data in evidence.json. On shop, Order#summary overlaps the
first batch. Count the overlap only once.

## Joint certificate

Run `ruby "$f/joint.rb" "$shop" "$out" "$new_output" "$joint"` after
both fresh replays. Recheck via
`bash "$f/joint_lean.sh" "$joint/joint.json"`. It compiles library
prefixes of the two standalone Lean files to avoid conflicting main
definitions. The first seven entries correspond to generated signatures,
the next two to synthetic withdrawal controls and the final eight to
malformed or conflicting inputs. The 139 positions use the owner, kind,
selector and parameter index or the explicit external key. Independent
evidence for normal strings does not replace any missing dispatch proof.
The typed fallback can apply only to matching identities. Conflict
checking compares the rendered strings literally, so equivalent spellings
can cause conservative rejection. Authenticate the evidence population
by regenerating from the trusted source and premises. Editing both an
identity and its reference in the standalone JSON changes the problem.

## Primary key reader experiment

Run on a separate copy of the checked output.

```sh
ruby "$f/primary.rb" "$shop" "$out/checked/sig" "$keys"
(cd "$shop"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby "$f/primary_exits.rb")
for reader in scarp steep; do
  (cd "$main"; SIGFACTORY_CHECKER=$reader bundle exec ruby -Ilib "$audit" "$matrix/focus" "$keys/$reader.json" "$keys/sig")
done
```

Use absolute paths and unset NOTED. Compare calls including declaration
owners and diagnostics against the first arm of each verified report.
This separate projection only handles scalar primary keys and ordinary
ActiveRecord id dispatch. It assumes the boot and source agree, the field
codec is correct, TypedId class resolution is stable, and no override
changes the reader. Nil is allowed even on columns with NOT NULL. Multiple
explicit setters in one source file cause rejection. The synthetic two-key
example checks dispatch without accessing a real application database.

## Bundle

Run `ruby "$f/bundle.rb" "$shop" "$out" "$new_output" "$bundle"`.
Recheck with `bash "$f/joint_lean.sh" "$bundle/bundle.json" bundle`.
The first case is expected to pass. Seven mutations should fail.
The aggregate certificate binds 139 positions and eight additional
readers to the same reparsed output. The supplied boot population is
an external premise. It must be regenerated from a trusted snapshot.

## Boot lookup and the unsaved view

Run `bash "$f/live_probe.sh" "$shop" "$bundle" "$main" "$audit" "$live"`
on the disposable fixture. Recheck the encoded reader decisions using
`bash "$f/joint_lean.sh" "$live/live/live.json" live`.
This experiment expects an unsaved interface per model. Both declarations
are withdrawn together on lookup mismatch. The synthetic missing send
distinguishes stale typing from an actual loss of receiver evidence.
An absent diagnostic after withdrawal is not evidence that the call works.
Boot lookup identity alone cannot authenticate a method body or guarantee
unchanged dispatch later. This check covers id reads only. Foreign keys,
writes, aliases, other derived facts and job delivery require their own
dependency checks. Never install the mutated control views.

## Synthetic Active Job delivery

Run `bash "$f/entry.sh" "$shop" "$bundle/keys/sig" "$main" "$audit" "$jobs"`
on a disposable fixture. The temporary jobs are loaded only in the
in-memory test process. No job is enqueued. Seven receiver contexts use
one inherited identity body. There are no application jobs in this shop.
The generated interfaces are body-entry projections, never signatures for
caller input, the queue transport or the inherited method on all receivers.

An initial Coupon and boolean flag are supplied in the experiment.
The ordinary arm checks only the whitelisted callback syntax, exact
ordered hook sites, matching effective perform definition and one
continuation. Only the first argument is modeled. Opaque denotes a value
write with an unknown result, not an arbitrary control effect. Normal
delivery without extra mutation, receiver aliasing or bypass is a premise.
The after-write does not affect the already-entered body. Evidence of a
late registration invalidates the old chain. The unknown-input control
keeps unconditional overwrites. The optional to_s contract is separate.
The synthetic readers expose only supported contexts. Their diagnostics
measure unavailable projections, not Rails code defects. Neither the
helper positions nor the seven receiver contexts change the shop denominator.

A separate specialization compares the effective Coupon method and
Kernel#to_s bound to the same sample receiver. Comparing the unbound
methods gave a false negative in this fixture. This is boot evidence only.
The specialization assumes exact Coupon input, ordinary Kernel semantics
and stable dispatch on all such instances. Unknown input, a failed lookup
or a changed chain must not gain this result. The optional protocol RBS
is used as an equality control, not as a source of the inferred tags.

## Static controller research

This is a sigfactory experiment. Use a read-only input tree and an output
directory outside it. The static scan does not boot the target or consume
its signature files. Only the separate synthetic probe uses Rails.

```sh
ruby "$f/request_test.rb"
ruby "$f/request_bundle.rb" "$input" "$fresh"
bash "$f/joint_lean.sh" "$fresh/certificate.json" requests
probe=$(realpath "$f/request_probe.rb")
(cd "$shop"; RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby "$probe")
```

The first five decisions accept the full projection and four individual
lookup withdrawals. The final four reject an altered parameter object,
a missing nil, removed holes and reversed evidence. The denominator is
all explicit def nodes in app Ruby files, one result plus the syntactic
parameters of each. No generated definitions or call positions enter
this metric. Public route accessibility is not inferred. The projection
is a conditional source-only lower bound for these rules. It cannot be
added to another analysis without joining declaration identities.

Inputs assume ordinary dispatch to the Rails APIs, standard parsed request
objects, normal filter evaluation, no nonlocal exit or hidden local
rebinding, unmodified model constants and matching reflection, and the
source classification of owner and visibility. The Rails contracts cover
normal returns only. A required key can hold a scalar and a subsequent
permit may raise. Only expect with one hash filter and a nonempty list
of scalar field names is covered. Scalar expect and arrays of records
are excluded. A successful merge or local write preserves the outer
object type, without any guarantee about its fields. The memo arm needs
a closed-writer premise covering all preceding callbacks. The default
combined run uses the local arm, which excludes memoization.

The separate Lookup model follows the normal record, nil and raise cases
of the fourth researcher's finder rules. No persisted field guarantees
follow from find_or_initialize_by. The checker trusts Ruby extraction,
boot assumptions, API selection and RBS parsing. Regenerate all stages
from trusted sources before comparing the submitted certificate.

### Compare the conditional request slice against a saved generated tree

Run from verification with the pinned Lean toolchain, Prism and RBS 4.3.0.
Pass an empty destination name and only the generated product RBS directory.

```sh
ruby derive/request_compare_test.rb
ruby derive/request_bundle.rb targets/lobsters "$fresh"
ruby derive/request_compare.rb targets/lobsters "$fresh" "$product" "$report"
```

The comparator regenerates the evidence and requires byte agreement on plans,
certificate and baseline signatures. It counts explicit direct declarations only.
An optional block is tolerated for a zero-argument call. Return spelling, shape,
visibility drift, ambiguous definitions and missing direct declarations remain
separate. No inherited dispatch, mixin resolution or type equivalence follows.
No overlay is applied. Keep the report local as it contains signature excerpts.

The two admin fallback traces use manually pinned source hashes. Their lowering
assumes normal Rails finder semantics, ordinary record truthiness, unchanged
local bindings, an admin implying a still-truthy user at the guard, and no normal
completion of the vote setter on an Array (including argument evaluation).
Earlier exceptions are outside the normal result. Changing either body drops
that witness. Module membership, visibility and the Ruby to IR correspondence
remain external. The Lean example shows why the guard premise matters.

### Normal exits and nullable projection

From verification after the request run, use fresh output paths for each step.

```sh
ruby derive/outcomes_test.rb
ruby derive/outcomes.rb targets/lobsters "$fresh" "$exits"
ruby derive/pick.rb targets/lobsters "$exits" "$projection"
bash derive/joint_lean.sh "$projection/cases.json" pick
```

These are research-only candidate fragments, with one declaration per method.
The combined file is reparsed, not installed. Each normal exit tag assumes
the named protocol at the corresponding send. The receiver, default scope,
source lowering, natural return coverage and schema currency remain premises.
No grouped count, callback behavior or exception freedom is inferred.
The projection experiment pins a single table and method body. String is
a supported input slice, not a closed-world upper bound on callers. Only
direct sends inside explicit method bodies are inspected. The four conversions
are rederived without the generic to_i premise. Integer and nil conversion
are both required even when the column is constrained, since pick can miss.
Schema digest and call sites are side evidence outside the Lean predicates.
Rerun extraction when changing the source, schema or API premises.

### String search keys and pair projections

From verification after the projection step, with ActiveSupport installed:

```sh
ruby derive/keys_test.rb
ruby derive/keys.rb targets/lobsters "$projection" "$keys"
ruby derive/pairs.rb targets/lobsters "$keys" "$pairs"
bash derive/joint_lean.sh "$pairs/pairs.json" pairs "$(realpath "$keys/keys.json")"
```

The first extension proposes a String input domain from string-column
equality, regardless of whether callers have been seen. It does not constrain
other valid Rails inputs. The second uses a two-column pluck followed by to_h.
The Hash type describes stored pairs, not total lookup. Missing keys can
still return nil. Model table mapping, absence of scope or attribute overrides,
ordinary database casting and dispatch, direct public class membership and
source extraction are premises. In particular, tableize uses the host rules.
Only the exact supported schema syntax is decoded. Rerun the entire chain
when facts change. The arm numbers refer to local contract withdrawals,
not one global environment shared across all stages.

The additional no_schema.rbs arm rolls back all three schema projection
layers (pick, string key search, two-column pluck) together to the
pre-projection certificate. This is not a withdrawal of all Rails or
implicit database assumptions. The previous search baseline must fail
as a purported rollback even when the last Hash result has been removed.

### Controller guards and persistence helpers

Run from verification after the pairs step.

```sh
ruby derive/story_actions.rb targets/lobsters "$pairs" "$keys" "$actions"
```

The script pins three controller bodies and five helper bodies. The receiver
locations are source evidence only. The guard lemma assumes a normal finder
outcome, a truthy error on absence and stable local bindings through the send.
It does not establish authentication, user identity, id presence, a successful
redirect or the safety of edits. No callback is assumed to run.

The callee signatures are supported domains under conventional associations,
integer foreign keys, normal save! returning true, unmodified dispatch and no
nonlocal exit. Both ids must be present for caller coverage of the integer
domain. For forwarded results the final send must resolve to the pinned helper.
The Lean verifier checks exact slot reconstruction, target dependency and
withdrawal. It trusts body lowering and the Ruby binding of the schema and
slot ids. The no_schema arm rolls the four explicit schema layers back together.
