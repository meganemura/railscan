# Rule audit

Run from the unpacked directory. Use Bash, Ruby with Prism, Active Record,
SQLite, Action Pack, Action Mailer, Steep and Lean. The runner uses local
sources only. No server or application database is used.

    bash run.sh >run.log 2>&1
    ruby delta.rb baseline/fd208876.json

DATA points at two frozen source snapshots under lb/app and wb/app, schema.rb
and wb-schema.rb, tables/s5.tsv and base943.tsv, and kw2/{lb,wb}/rows.json.
These private inputs are not included. Without them use the included ledger
and run individual probes, or run the Lean commands at the end of run.sh.
The runner expects src/ to contain the pinned library and checks blobs.tsv.
It checks patch.tsv before building disposable overlays. The D1 and D3
overlays apply parameters.rb only and D4 applies keyword_record.rb only.
Conflicting workspace/cache edits are outside the combined selector test.
The literal alternative runs separately on a fresh copy with the three overload
patches. It does not stack on either superseded normal-exit patch.

## Meaning

families.psv is a manual inventory of rule families. ledger.rb expands query
entries, generated method tables and all serialized contracts. New emitters
require a fresh source review. Line numbers locate the first matching anchor.
The source areas are models, controllers, helpers and jobs. Exposed means
syntactic candidate occurrences, including incompatible receivers. NA means
no usable static selector. In particular, zero cannot exclude dynamic use.
Typed context counts unique enclosing slots from earlier snapshots; result
rows use return slots, parameter rows use argument slots. A dash or untyped
is not counted as typed. Weight sums both contexts. No evidence of a rule
actually firing follows from a match. risks.tsv narrows selected syntactic
patterns without resolving calls. No application source is executed.

Theorem means a complete source-to-signature proof. model_lemma names related
results only. Family names do not assert that a theorem covers a given member.
Rows.lean instantiates four shared event obligations. The comments record
additional premises which are not discharged by these definitions. Missing
evidence invalidates the dependent judgment, including after a change in
source, resolution, configuration, body or effects. Discard and recompute
affected slots. No new axioms. BodyKey models active bodies only, excluding
the special unloaded and unwritten cases.

A counterexample can break a premise or an isolated selector without
demonstrating a false output of a complete checker. Unknown means no witness
recorded. Probe-only includes selector reuse and observations of related
receiver shapes. Exceptions are observations, never successful type checks.
Open rows lack a specific runtime probe. body_checks counts negative
mutations of the shipped standing predicate independently of runtime coverage.
A verified hash does not guarantee effective dispatch. For the test of
method displacement the synthetic answer is marked displaced. The runner
does not install a replacement in every library.

## Incremental review

Preserve index.json before refreshing the snapshot. Compare the main trees,
check the source manifests, update anchors, rerun ledger.rb, finish.rb,
bodies.rb, and pass the preserved index to delta.rb. Review changed keys,
including added and removed keys. The index conservatively includes whole
source files and common dependencies. A contract also depends on its decoded
entry and authoring file. It ignores line shifts and revision labels. Check
new emitters, dependency changes and toolchain changes manually. Re-run the
relevant probe files separately for changed rows. Never apply historical
patches blindly to a new main. The archived baseline uses the same counters
and source inputs with the previous strategy authoring file.

For a synthetic-only replay from the archive use bash verify.sh. It stages
a fresh temporary copy, reuses the recorded counts, skips the application
screens, and repeats the isolated rule probes and Lean checks. runtime.tsv
is a separate check of body digests and active methods against the installed
libraries. The writer probe assumes a public method and declared core String
and Integer. It checks withheld and obstruction without emitting an RBS file.
