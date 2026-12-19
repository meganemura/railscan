## Preserving the caller type across mixed writes

Use the Rails fixture checkout and P from relation_exits.md. Run
ruby relation_transfer_test.rb and the following commands with
CONSTRUCT=1 STORE=1 SELF_RESULT=1 throughout.

    bundle exec ruby -Itest "$P/relation_live.rb" scarp > /tmp/d.scarp
    bundle exec ruby -Itest "$P/relation_live.rb" steep > /tmp/d.steep
    bundle exec ruby "$P/relation_transfer_compare.rb" /tmp/d.{scarp,steep}

Repeat with EXTERNAL=1 and then with EXTERNAL=1 RELAY=1. Each fixture
has its own baseline. Generated return declarations alone count. The
body of prepare was already self but the baseline declaration was
untyped. SELF_RESULT projects this additional result from the witnessed
source and method lookup.

For one class with a single private writer that ends in assigning the
input, two proofs have different invalidation rules.

1. For storage, require all writes, all private entries and stable
   dispatch. Check the source and destination on the same call line,
   the actual argument type and the return signature of its producer.
   A second target, a missing result, a spread argument, a changed
   source or another writer invalidates this certificate. Join all
   inputs and nil for an uninitialized read. An existing field signature
   is never overwritten.
2. For the normal return, assignment returns its argument. This relation
   is universal in the input, even when the set of callers cannot be
   closed. With a storage certificate, use its domain as an upper bound.
   Without it, do not project any field or reader. An exact forwarding
   edge can preserve the relation through one more call. Iterate until
   no identity is added. A forwarding cycle with no identity stays open.

The union-only variant returns Alert or Topic or nil from both callers.
The bounded variant distinguishes Topic or nil from Alert or nil and
keeps both possibilities in the reader. The open entry can store any
object, so the old reader and field types must disappear. This is not
a reason to lose the two callers' return types. For the symbolic relay
check that each input reaches the call unchanged and that there is one
observed exact dispatch to the previously proved definition.

The template-specific edits and order of stages belong to a research
replay. No template names are evidence of a result. Rebuild after source,
boot, contract or lookup changes. Exclude reflective dispatch, open
classes and external writes from the closed storage claim. Do not use
these signatures as verified product output or rename evidence.

Run ruby "$P/relation_transfer_counts.rb" /tmp/d.scarp /tmp/d.steep with
the same flags. The source inventory counts all explicit methods, their
parameters and the one explicit ivar, including methods without an answer.
The generated score accessor adds two results, a writer argument and one
implicit storage slot, all still open. Scopes and framework boilerplate
are not application defs. The rest of the fixture is not measured.

| Variant | Returns | Inputs | Field | Complete / partial / missing | Calls |
| --- | --- | --- | --- | --- | --- |
| Two private edges | 13/14 | 1/12 | 1/1 | 3 / 10 / 1 | 42 to 44 of 48 |
| Unknown extra entry | 11/15 | 1/13 | 0/1 | 1 / 10 / 4 | 43 to 44 of 49 |
| Extra entry and forwarder | 13/16 | 3/14 | 0/1 | 3 / 10 / 3 | 44 to 45 of 50 |

All explicit slots began open. Including the four implicit score slots,
the conditional yields are 15/31, 12/33 and 16/35. Compare to each
fixture's own baseline. No dynamic call or unobserved public argument is
removed. In the relay variant measure the same source both before and
after extending the parametric identity; two results and two inputs are
gained over the open-only rule. The last two stages deliberately leave
both storage readers unresolved in that variant.
