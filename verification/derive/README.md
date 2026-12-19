# Conditional derivation, phase one

Use an isolated archive of ea8278c2e21e3fa051f814ee2a3b51e81cdce55a
with its locked verifier and shop gems. Start in the research repo root.
Only the temporary copy loads its own SQLite schema. The copy has no
handwritten signatures, prebuilt facts or custom type registrations.

    bash verification/derive/setup.sh "$MAIN"
    # s is the first output line
    m=$PWD/verification/derive
    out=$PWD/tmp/first
    bash "$m/run.sh" "$s" "$out"
    bash "$m/revoke.sh" "$s" "$out" "$PWD/tmp/second" api/exists
    (cd "$MAIN" && bundle exec ruby -Ilib "$m/compare.rb" "$s" "$s/sig/sigfactory" "$out/sig")

Count every Prism DefNode under app/**/*.rb, including association and
scope blocks. This excludes templates, tests, generated readers, macros
without a def, and vendor libraries. Keep unmatched and multiply defined
sites in the denominator. Count explicitly declared arguments, including a
block argument, plus one return per definition. The optional block that
the writer puts on ordinary methods is not a source parameter. Void is
not a concrete return even on initialize. No existing type is overwritten.

Plan.lean computes proposed RBS types. It proves propagation under the
stated API and flow interpretation, and computes all receivers in the
finite model catalogue satisfying the association and field requirements.
The Ruby recognizers, API premises, choice of supported input domains and
completeness of the catalogue are research assumptions. A parameter here
is a conditional input contract, not an assertion about all callers.
In particular the normal profile assumes conventional scalar or resource
URL arguments, homogeneous value objects, a boolean flag convention and
standard Rails dispatch. A query keyword uses the corresponding generated
schema domain. Changes to the app, schema, library or lock require a new
run. Avoid using the output for edits. A nilable key or changed dispatch
can invalidate a stronger inference as documented in verification/app_rbs.

The temporary output includes all RBS files, declarations before and after,
per-slot source and dependencies, changes and counts. Compare diagnostics
as sets with the same verifier. Test results are not general validation.

## Comparing public contracts and direct body returns

Run in new directories after the setup above. The optional INPUTS variable
names the registration JSONL from 1523 cbd5d08d. Without it the same shop
contracts follow from local facts. The registered singleton subset cannot
replace the domain of Type.new(self). Doing so added a typed_id.rb:10 error.

    lean "$m/Rules.lean"
    bash "$m/run.sh" "$s" tmp/public
    BODY=1 bash "$m/run.sh" "$s" tmp/direct
    BODY=1 RAW_SUPER=1 bash "$m/run.sh" "$s" tmp/unmatched
    BODY=1 bash "$m/revoke.sh" "$s" tmp/direct tmp/off api/nilSuper api/optionalAdjust api/pair api/streamExecutor
    bash "$m/revoke.sh" "$s" tmp/public tmp/no-sum 'unsaved association returns literal 0'
    root=$PWD
    (cd "$MAIN" && bundle exec ruby -Ilib "$m/compare.rb" "$s" "$s/sig/sigfactory" "$root/tmp/public/sig" "$root/tmp/direct/sig" "$root/tmp/unmatched/sig") >tmp/comparison.jsonl
    ruby "$m/check.rb" tmp

The public view preserves all nine void slots. The direct view models
private initialize calls. Seven return the last assignment. CRuby v3_4_8
struct.c rb_data_initialize_m returns Qnil on both normal exits. In
ActiveModel 8.1.4.1 Type::Value#initialize with no arguments ends in a
write of the default nil limit. This requires two research-only parent
contracts. RAW_SUPER omits those contracts for a negative control.
Neither the returned value nor the special parent overloads change the
result of Class#new. None of these overlays should be installed.

The block result parameter A depends on a block accepting Numeric. An
integer-cent profile bounds both rest arguments. A non-local escape is
outside this ordinary return profile. The two-field Struct schema is
invariant and assumes all mutation including []= respects the destination
field. The generic constructor schema is for ordinary positional or
keyword construction without custom subclasses. Dimensions[Integer,String]
followed by an indexed string write to width violates this premise.
The tracking protocol covers the library's own tokens, not arbitrary
coercible values. Kernel guard inputs require ordinary Kernel receivers.
The ActionCable executor result assumes the default 8.1.4.1 event loop
and concurrent-ruby 1.3.8, including nil after unsubscribe. Sum includes
literal zero for a skipped association query and decoded zero for a real
empty query. CurrentAttributes requires every write to respect the
boot-derived provider domain. None of these input profiles is evidence
of every external call. Receiver and method recognition are still trusted.

Rules.lean proves the local semantic implications independently of the
recognizers. Plan.lean computes the actual proposals. The two models do
not prove Ruby execution, source matching, or RBS rendering. positions.json
lists the baseline, conditional and direct results. Join by id to plan.json
for the rule dependencies and source spans. results.json ends in the
machine-readable list after Lean's axiom reports. The optional comparison
with 1523 and 1526 uses their existing shop artifacts, not part of setup.

    ruby "$m/join.rb" positions.jsonl "$s" tmp/public/sig "$ONE" "$FOUR" tmp/union.json "$FOUR_OVERLAY"

The grid uses the Prism name offset, parameter offset (null on return),
file and SHA. A union of occupied slots does not prove equality of types.

## Dependency replay

Plan.needs contains prerequisite slot ids for selected chains. The Lean
closure theorem covers every path in this declared graph for unique ids.
The runner checks uniqueness. Fuel bounds cycles. Remove an id or a named
assumption with revoke.sh. It recomputes plans and compares the snapshots
before replaying. Use the same INPUTS and BODY options as the prior run.

    BODY=1 bash "$m/revoke.sh" "$s" tmp/direct tmp/rate api/integerProduct
    BODY=1 bash "$m/revoke.sh" "$s" tmp/direct tmp/receiver api/receiverSet
    bash "$m/revoke.sh" "$s" tmp/public tmp/restricted 'input profile/tracking_number output only' 'input profile/text fragments before compact.join'

The last run excludes six client protocol slots. They are supported
inputs, not unique inferred concrete classes. Absence of a graph edge
does not prove independence. Rerun downstream analyses, including field
propagation, whenever the upstream output changes.

## Calls beyond the 136 slots

Use field_domains.rb and flow_audit.rb from 1522 87cb915d, pd comment
76c0ca5f-1e9f-4ced-b140-b4d71996e6d0. Set PEER to the absolute directory
containing those scripts. Keep CLI source annotations off. Start with a
fresh public run above. Do not reuse a previous fields directory.

    ruby "$PEER/field_domains.rb" "$s" tmp/public/sig tmp/fields
    ruby "$m/project.rb" "$s" tmp/public tmp/fields tmp/project
    root=$PWD
    for mode in scarp steep; do
      (cd "$MAIN" && SIGFACTORY_CHECKER="$mode" bundle exec ruby -Ilib "$PEER/flow_audit.rb" "$s" "$root/tmp/$mode.json" "$s/sig/sigfactory" "$root/tmp/public/sig" "$root/tmp/fields/sig")
      (cd "$MAIN" && SIGFACTORY_CHECKER="$mode" bundle exec ruby -Ilib "$PEER/flow_audit.rb" "$s" "$root/tmp/$mode-projection.json" "$s/sig/sigfactory" "$root/tmp/fields/sig" "$root/tmp/project/sig")
    done
    ruby "$m/audit.rb" tmp/{scarp,steep}.json
    ruby "$m/audit.rb" tmp/{scarp,steep}-projection.json

This second denominator is the checker call population under app and test.
The two checkers can include or omit a trailing block's span. audit.rb
uses exact spans within each checker, via flow_audit.rb. Across checkers
it ignores end positions only for unique file, start and selector keys.
Neither check proves that the calls dispatch to an intended rename target.
