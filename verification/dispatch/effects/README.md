# Write reachability experiments

Run `bash verification/dispatch/effects/check.sh` with Ruby 3.4, Prism, Steep
and Lean 4.36 from the research checkout. Supply reviewed pd patches as
described in sigfactory-1526 b4e91db1 and 70c521b4. Also copy the ②
array_effect_cases.rb fixture (blob 422d384dc0933b23816478c3ec570cb354768305)
to tmp/effects2. Use only these trusted generators. MRI executes generated
samples separately from the path calculation.

Each tmp/unique.jsonl row identifies the generated source by digest and
scenario. For the six dispatch controls the source has a normalized observer.
Per path, event indices start at zero. Each event begins with operation,
half-open byte offsets and a stack of method and activation indices.
Write carries allocation ID, slot and origin. Yield, kill and replace carry
allocation ID, slot and prior write index. Begin/end delimit normal iteration.
Escapes invalidate future use of the same identity. Ranks support the
write-to-yield edges only. The ResultGraph sink combines actual consume
arguments across supplied contexts. A gap vetoes retention even after a
known observation. Keep means a nonempty Token-only conditional projection.

The accepted inputs are the generated fixtures only. Premises include
closed entries, reviewed unique dispatch and lexical constants, sequential
execution, plain mutable arrays with ordinary builtins, fresh relay,
inert constructors and observer, no other observers, no caller binding
access, trace hooks, reload, concurrent mutation or ambient alias. Controls
pass both Boolean cases and a symbolic external element with no assumed
nominal type. Helpers return unused results. Explicit raise models unwinding
through ensure only. Unsupported forms and exhausted budgets yield gaps.
There is no inference of these premises from a successful run.

Escape defaults to unknown. The argument contract permits mutations of
the supplied flat array only. The field contract additionally permits
writes through current array fields. Both require normal return and exclude field
rebinding, hidden object graphs, further reentry, or unrelated side effects.
The same Ruby digest can require different contracts. Never cache by digest
alone. An independently justified callback and entry inventory is necessary.

Flow.check certifies the supplied finite relation. EffectPath.sound (in
EffectPath) covers the append-only Setup model with fixed aliases in the
loop. The Ruby-to-model correspondence, inventory completeness and effects
of arbitrary Ruby methods are outside both checks. No production issuance.
