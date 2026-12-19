# Checking proposed exits against a Ruby definition

This is a build-side experiment. It does not emit RBS or change any contract.
As in [Rack Proof](https://github.com/nateberkopec/rack-proof), keep the
executable specification separate from the code supplying observations.
Here the producer supplies a claim. Lean decodes a second input, the original
definition bytes. No proposed AST is trusted to describe its branches.

## Replay

From the repository root, use the verifier bundle, Lean 4.36.0 and a verified
shop archive cache. The output directory must be new.

~~~sh
d=verification/proof_ir
lock=test/fixture/shop/Gemfile.lock
bundle exec ruby verification/dependencies/cache_shop.rb tmp/cache
bundle exec ruby "$d/collect.rb" "$lock" tmp/cache tmp/exits activemodel activerecord rack actionpack
bundle exec ruby "$d/replay.rb" "$lock" tmp/cache tmp/exits/rows.json
bundle exec ruby "$d/source_exits_test.rb"
~~~

A row identifies the archive by full gem ID and SHA-256, then the path,
lexical method key with ordinal, tree-1 digest and half-open byte span
(`start`, `stop`). It records the method name and whether it has the one
supported parameter. The ordered `exits` entries carry a one-based line and
a value origin. The common tags are `self`, `true`, `false`, and `nil`.
`arg:0` identifies the first required positional argument. A name beginning
with `@` denotes a read from the receiver. Preserve duplicates and order.
An analyzer with an unknown exit must withhold that candidate. Keep any
assumptions about hidden nonlocal control explicit when combining evidence.

Replay reads the lock and archives again, checks the binding, rejects duplicate
subjects, and produces Lean input using byte lists and fixed constructors.
It does not load the proposer. It proves a statement per submitted row.
An omitted row has no theorem. No completeness of the inventory is claimed.

## Scope of the theorems

The decoder accepts a three-line definition with zero or one required
positional parameter. It also accepts header and expression comments,
whole comment lines before the body, and nullary single-line definitions
with one atom. The body is an atom, a ternary with three atoms or a short
circuit with two atoms, with single spaces between tokens. A parameter
read must match the declared name. A direct projection certificate checks
the local name from the compiler as well. A method name has a lowercase
ASCII initial or underscore, may contain digits and may end in ? or !.
Unknown syntax fails closed. For example, an early return before an atom
is not a single expression.

Archive extraction returns binary strings. Both source readers start with
UTF-8 and honor magic comments. Byte offsets always refer to the unmodified
archive. Collection saves encoding and parser failures in `refused.json`,
including the source hash. A failed replay stops the entire submitted batch.
Unsupported shapes outside the candidate set are not parser failures.

For any frame, `sound` proves existence of an evaluation and coverage of
every resulting value by the list of origins. For a single origin,
`singleton` proves equality in both directions. In particular, reading a
field gives the entry value of that field, which may be nil. This says
nothing about the types of earlier writes. The alternatives of a short
circuit can include unreachable operands. Never turn the list alone into
an exact union type.

The model assumes entry into the identified definition, ordinary synchronous
evaluation, nil for an absent field and no external change during evaluation.
Trusted links include the lock and checksum loader, Prism and the body reader
for syntax validity, owner, boundaries and digest, serialization into Lean,
the correspondence of the decoder and semantics to Ruby, and the Lean kernel.
The kernel checks the bytes it receives. It does not authenticate an archive
or establish runtime dispatch. RBS decoding and conformance remain separate.

## Matching compiler evidence

Replay also requires MRI's explicit `compile_parsey` entry point. It compiles
the whole file without evaluating it and requires a matching method label,
byte span, physical lines, frame layout and empty catch table. Generic
`compile` can use Prism. The independent check fails if parse.y is unavailable.
The bytecode adapter drops event metadata and resolves forward labels into
instruction distances. It rejects unknown instructions. Lean checks the
complete normalized instruction list and proves `agreement` for every frame
and value. Six steps suffice for every accepted program. Even with identical
exit lists, replacing a disjunction with a conjunction changes the branch.

For an optional comparison, supply the companion ExitEquations Lean model
and OriginReplay Ruby reader, keeping the reader beside its dependencies.
The driver checks the expected file hashes and exercises every two-field
short circuit in the supplied inventory.

~~~sh
bundle exec ruby "$d/pair.rb" "$lock" tmp/cache tmp/exits/rows.json "$model" "$reader"
~~~

The compiler, instruction adapter and both source readers still have to
describe the same Ruby program. The compiler evidence does not establish
that the application invoked the definition. A method body can be shadowed,
an alias can retain an older implementation, and a class can be reopened.

## Checking the label adapter

The distance calculation is checked against a second stream. Ruby retains
the distinct branch opcodes and original label names as bytes. Lean compares
that stream with `assemble` and executes it by scanning forward for the
referenced label. `labelAgreement` proves that this execution and source
evaluation have exactly the same results on all frames. The mark takes
one extra step in the labelled model. This comparison does not establish
that every VM instruction was serialized faithfully. Both representations
still share the adapter for operand reads and ignore trace events.

## Checking reader output without decoding RBS in Ruby

Pass `--members` to both collection and replay to require the existing
`Readers.infer` and `Readers.function` proposals for direct literals,
receiver returns and parameter projections. For example, from the root:

~~~sh
bundle exec ruby "$d/collect.rb" --members "$lock" tmp/cache tmp/members activemodel
bundle exec ruby "$d/replay.rb" --members "$lock" tmp/cache tmp/members/rows.json
~~~

Each candidate is a single instance member stored as text with its source
evidence. The generated Lean input contains its original bytes. A reader
proposing the wrong name, arity or result, an additional overload, or
`[T] (top) -> T` for a projection fails the check. A missing candidate in
the required subset fails replay. The independent model in `MemberBytes.lean`
defines the meaning of the accepted canonical spellings. Its projection
case quantifies over all predicates on values. Its self case proves identity.
`machineMember` connects these conclusions to the execution of labelled code.

The prototype checks candidates at lexical definitions, including definitions
that may be private, conditional or replaced. It does not check whole RBS
files, class headers, lookup rules, name resolution, actual application calls,
or the consumer's interpretation of RBS. The candidate's recorded assumptions
remain obligations. A field name alone does not justify a result type.

## Completeness relative to a second inventory

For an all-library audit, use all package names from the lock when collecting.
Supply the path to the pinned OriginReplay reader as the fourth positional
argument to replay. Its dependencies must be available beside it.

~~~sh
names=$(bundle exec ruby -r ./verification/dependencies/inventory -e \
  'puts Inventory.packages(File.read(ARGV[0]),ARGV[1]).map { _1.fetch(:name) }' "$lock" tmp/cache)
bundle exec ruby "$d/collect.rb" --members "$lock" tmp/cache tmp/all $names
bundle exec ruby "$d/replay.rb" --members "$lock" tmp/cache tmp/all/rows.json "$reader"
~~~

This stricter mode visits each Ruby file under lib/ of every verified package
even when the proposer supplied nothing from that package. It requires exact
coverage of the second reader's direct-origin inventory. Lean checks equality
of sorted span lists, positive lengths, bounds and disjointness per file.
A receiver with no eligible method is outside that inventory. Failure can
mean the second reader admits syntax the Lean decoder cannot yet handle.
Never silently filter the expected set to the intersection of two readers.

Trust still includes enumeration of archives and files, the second reader's
definition of eligibility, grouping and serialization. The per-file theorem
does not establish completeness for arbitrary Ruby code. Without this option,
replay remains a per-row check.

### Boot comparison (optional, MRI only)

Set SOURCE_EXITS_SNAPSHOT to a fresh output path on the complete
replay with --members and the independent inventory reader. Keep the
printed SHA-256 separately from the JSON. After boot and eager loading,
use the two pinned 1523 reader files in a trusted directory.

```ruby
require_relative "../../../verification/proof_ir/live_members"
LiveMembers.reader(ENV.fetch("LOADED_READER_DIR"))
report = LiveMembers.verified(File.binread(ENV.fetch("SNAPSHOT")),
                              ENV.fetch("SNAPSHOT_SHA256"))
p report.fetch(:candidates)
```

Run `ruby verification/proof_ir/live_probe.rb "$LOADED_READER_DIR"`
outside the app for adversarial synthetic checks. The digest binds a
local artifact to its replay log. It cannot authenticate the producer.
A public match concerns a single lookup root at observation time.
Singleton methods can change a send while leaving that root unchanged.
No atomic snapshot, closed receiver set or exported signature follows.
The reader, reflection API, VM decoding and boot environment remain trusted.

### Lookup transfer

Compile SourceExits.lean and MemberBytes.lean to a temporary LEAN_PATH
as in replay.rb, then run `lean Lookup.lean` from this directory.
For one ordinary public send, the input is the ordered chain for the
given name. Only proved absence permits skipping a slot. Represent
uncertainty, undef and inaccessible entries by a barrier. Argument shape
is zero or one positional argument. The model excludes refinements,
method_missing and mutations during the call. It proves successful return
and the member condition for every frame when the first hit matches
both arity and verified code. An arbitrary suffix is harmless.
The mapping from Ruby to these slots remains an obligation. The optional
probe uses public_method only on synthetic objects since that operation
can call user-defined respond_to_missing?.

Frontier.lean permits finitely many optional overrides followed by a
mandatory body. Every possible first hit must independently pass the
same byte-level member and VM checks. The proof covers every chain
realizing that evidence, including all misses before the fallback.
An unobserved definition cannot be treated as an optional absence.
Coverage and argument shape are explicit external obligations. Equal
member text in unrelated classes is insufficient evidence of a chain.

### Mixed literal overrides

In the eager-loaded fixture, require ancestor_pairs.rb, load the pinned
reader as above and save JSON.generate(AncestorPairs.run(payload, sha)).
The immediate flag compares the observed super owner and code identity.
It does not establish dispatch closure. For a diagnostic replay compile
SourceExits, MemberBytes, Lookup, Frontier and BoolFrontier in that order
to a temporary LEAN_PATH, then run from the repository root.

```sh
bundle exec ruby verification/proof_ir/bool_pairs.rb "$lock" "$cache" "$snapshot" "$pairs" > "$LEAN_PATH/Pairs.lean" &&
lean "$LEAN_PATH/Pairs.lean"
```

Only fully witnessed super paths with boolean literal bodies are selected. Path
selection is untrusted. The generated theorem rechecks all bodies and
requires Realizes for the specific ordered frontier. The conclusion
uses the literal bytes of a separate bool declaration. No original
literal obligation is changed. For more than two possible targets the
caller must cover every intermediate body or decline the inference.
