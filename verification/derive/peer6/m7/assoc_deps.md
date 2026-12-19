# Withdrawing shared premises

After assoc_chain.md run
`bash verification/derive/peer6/m7/assoc_deps.sh tmp/r91/cert.I76NX9Dw`
with the same output directory. No application or job execution is needed
for this step.

Each rule has a member index, a conjunction of external assumptions and
a conjunction of earlier derivable member indices. Alternative rules
supply disjunction. The manifest has 783 rule instances over 782 members.
All indices include the auxiliary members. A fragment loss disables one
origin. A binding loss disables all origins sharing that association.
Local tokens stand for remaining premises at a declaration. These include
source validity, dispatch, input and effect assumptions.

Ruby computes closure from the empty set and offers scheduling ranks.
Lean reorders all original rules, verifies finite support and closure,
and compares the resulting losses with Ruby. checkedSchedule proves both
directions for any accepted replay. The order cannot introduce a rule or
remove one. A bad order can fail even when an alternate order succeeds.
A cycle without a seed yields no members. With a seed it can propagate.
The application theorem requires a semantic proof for each rule.

The first hand-written table at 55715398 missed the ModNote#user
receiver dependency of the username delegate. This left a stale method
when the user association was lost. The new extractor replaces that
table with bounded Prism traversal of eight bodies, two job guards and
the delegate. The 22 internal observations give 18 distinct edges. The
20 remaining call observations are explicit external premises. One super
binding brings the audit to 43 tokens. Source byte ranges are checked
for the calls, with super still checked at the owner level. The inverse
association lookup conservatively requires the reader. Receiver type
resolution relies on the candidate signatures and on source context.
It cannot establish dispatch or completeness on arbitrary Ruby.

AssocEdgeAudit.noDangling shows that every accepted caller keeps each
listed callee and requires every listed external premise, even with
multiple derivations. Removing the required evidence for any single
token is rejected. Repeated tokens can test the same underlying edge.

The 39 scenarios include the baseline. All filtered outputs are parsed
and checked against the surviving signatures. Losing only dirty removes
16 members, only assoc removes 601 and both remove 618. The extra loss
when combined is Comment#hat_previously_changed?. Losing the Comment
hat binding alone removes all nine methods. Story topic binding loss
removes 15. ModNote user binding loss removes ten including the delegate.
These conditional research counts say nothing about product acceptance.

    b3db12e82b5c3f06387630102aca6eec572d6947f068f300c593db0dffc4c3de  assoc_edges.json
    c2641e90fe5215dff9ec1bc11e2c9b25427eb655db74cc90571455190762270f  assoc_tokens.json
    f7e82f2cc1bea33543df170a1778a699267ae7f537dcf3d64857f80efc3cd846  assoc_rules.json
    a7fdde25e8bbddfdbdbe99cbb3666b9d60f1f497ec29ce9e8bba9092e5e1eb8f  assoc_order.json
    390a6719e1f7016a9ed3ef64bd35450f23ccbf82507d4fa308c763f843665f8e  assoc_cuts.json
    6255a8860fbc9a8e3035109015e49791ed0bd14bc7e663f6e10764aa157dc7d3  assoc_lost.json
