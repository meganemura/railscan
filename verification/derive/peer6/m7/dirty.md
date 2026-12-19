# Dirty guards and job callbacks

After concern_hosts.md run
`bash verification/derive/peer6/m7/dirty.sh tmp/r91/bypass16`.
Requires Active Record and Active Job 8.1.4.1. Pinned Lobsters input,
isolated SQLite models, no production or live queue activity.

| Artifact | SHA256 |
|---|---|
| dirty.json | cec1ded75554e562e1855cd03348b3406d64a63345f9aff9b7bbd6a913dd0d16 |
| tracked.rbs | c08cc82d60c0d10e5c8dac985f9a38ec6fd5f0965a62c920b9224cfa1dda5f33 |
| jobs.json | c6a9e61d292c80c4e4371d10ddcda87fb5f0ce4300b0b339e380fab31176d09d |
| scheduled.rbs | c17cfcc997b8b784cda18b68e9f62c326531fc0026ecdde49d85c5fcbe873682 |

139 → 154 → 156 conditional members plus two auxiliary members.
Fourteen generated column predicates and one belongs_to predicate are
called without arguments. The latter uses hat_id. The two handwritten
methods are Comment#enqueue_hotspot_index and Story#enqueue_sync_story_text.
Job class shells are only names for validation. No change claimed in
the fixed denominator until identity and overlap are reconciled.

Assume default column mapping, generated ownership, ordinary dispatch,
boolean dirty APIs, standard previously_new_record?, job constant lookup
and Active Job returning the job or false. No claim of successful delivery.
A skipped guard returns nil. A before_enqueue abort returns false.
The replay evaluates pinned callback slices with controlled guard results,
synthetic GlobalID and test adapter. It omits real app callbacks and job
bodies. Lean checks normal result containment for arbitrary flag sequences
and checks dependencies separately. Removing any used dirty fact blocks
the corresponding emission. Source to facts, environment fidelity, the
API model and RBS decoding remain external obligations. Regenerate on
source, schema, binding, guard or queue contract changes. No rename use.

LoopInput.lean is independent. Its least bound covers condition exits and
all break payloads at all iterations. Propagation requires covered call
sites and a sound dispatch relation. The string break disproves a nil-only
input. No matching loop assignment was used for the above counts.

## Ledger overlap

Run `ruby verification/derive/peer6/m7/job_overlap.rb tmp/r91/bypass16 tmp/r75/replay`
after dirty.sh against the two pinned historical ledgers. This read-only
comparison masks 977 before counting. It checks every slot identity and
the two owner, side, method, path, source hash, line and signature matches.

* saved 442 before withdrawal, 441 after withdrawal, 443 after adding
  535 and 956 (324 full, 4 partial, 441 missing).
* querychecked 1132 before withdrawal, 1131 after withdrawal and still
  1131 after replay (757 full, 10 partial, 2 missing).

Neither historical artifact is a current product estimate. Do not add
generated members to the 1143 slots. The later ledger gains independent
support and dependency cuts for two existing signatures only.
