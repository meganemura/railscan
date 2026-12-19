## Composing two independent summaries with block contracts

With e8bc7be5 and the Ruby 4 bundle, set P to verification/inference.
Run bundle exec ruby "$P/compose_records_test.rb". Repeat these commands
with no flags, REPROBE=1, MAP=1, and MAP=1 EXTERNAL=1.

    bundle exec ruby -Itest "$P/compose_records_live.rb" scarp > /tmp/c.scarp
    bundle exec ruby -Itest "$P/compose_records_live.rb" steep > /tmp/c.steep
    bundle exec ruby "$P/compose_records_compare.rb" /tmp/c.{scarp,steep}

There are 12 returns including void, 4 arguments and 1 ivar. Calls
are a separate census of the 29 positions in project.calls. Base is
the generated RBS for the entire synthetic source. No method body is
changed between ablations. Entry alone leaves pair unknown. Buffer
alone produces a tuple with an unknown tail. In combination they give
[nil, String] and [nil, Integer]. On the next pass the last reads are
distinct. A third pass types the arithmetic result. Clearing partial
array hints for a diagnostic probe did not recover the map results.

MAP looks for a single parameter, one block expression and no supplied
method arguments. Every source element must agree on a known nominal
type. Match the unique applicable zero-argument overload in the core
RBS environment. Save its entire overload set and the item type.
Ordinary Array#map preserves the element result in the output array.
A missing second source used to pass a truth-count check. Compare the
size of the distinct type set instead, and check the missing-element
regression. The rule assumes ordinary Array, no overriding the core
methods and the same dispatch as the fixture. Other block shapes stay
open. The signature updater only supports this client template.

On any source change discard the proof graph and recompute. EXTERNAL
replaces the previously known string with yield, keeping all methods.
No external block contract is supplied. Only counts, count and total
survive in Report. A missing block can also prevent normal return.

The final probe restores the original Entry arity. Its bare-class
checker results alone cannot establish the caller tuple types. Retain
the shadow proof and both original and final diagnostics, plus the
assumptions of frozen_gateway and fresh_append. The generated input
union is observed baseline output, not a universal input constraint.
Separate conditional counts from verification or rename evidence.

Repeat MAP=1 with PROJECTION=1 DISPATCH=1 for a numbered block and
a Symbol#to_proc projection. In that variant map must reach Array#map
uniquely and an explicit send must have a matching typed target before
its witness is used. A symbol has no send position and requires ordinary
Symbol#to_proc and core dispatch as explicit premises. Compare the
variant only against its own baseline. It has 28 call nodes, with 23
typed before and 27 after, plus one implicit symbol projection recorded
separately. The seven Report results agree with the named-block fixture.
