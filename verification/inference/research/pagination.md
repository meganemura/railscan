# Model-preserving pagination on normal paths

The source pattern motivating the probe is Search's limit(per_page)
and offset((page - 1) * per_page). Do not infer the semantics of an
intervening app scope such as for_presentation. The synthetic Slice
probe ends with to_a. No Lobsters coverage is measured here.

On 83f89f15 run with P the absolute verification/inference path:
`bundle exec ruby -Itest "$P/pagination_live.rb" scarp` and repeat for
steep, saving stdout. Run `ruby "$P/pagination_compare.rb" a.log b.log`.
Read live where/limit/offset/to_a owners, model, columns and the boot
digest. The input declaration for per_page depends on its literal body;
page includes nil because allocate bypasses initialize. Preserve the
exception branch from subtraction. Only the successful path supplies
an Integer to offset. SQL may independently raise. Reject missing columns,
unknown numerical inputs, open dispatch or a custom limit implementation.
The first trial used gift_wrap, a virtual boolean. SQLite rejected the
column. Use status and require a column witness before projecting.

On Shop, declarations 4/10 to 9/10 (returns including initialize void
3/7 to 6/7, arguments 0/1 to 1/1, fields 1/2 to 2/2). Complete 3 to 6,
partial 0, missing 4 to 1 (cold). store takes Array[Order], store and
fetch return it. @orders and orders retain nil before a successful write.
Calls 9/13 unchanged. Same subtraction diagnostic on line 9 and exact
snapshot restoration. Whole replay 23.731s/160444 KiB scarp and
35.209s/491004 KiB Steep. Conditional on the fixture's single private
caller and sole write, standard generated reader, closed relation
dispatch and model-preserving query operations. No product adoption.

With RELATION=1 the temporary shared QueryMethods signature returns self
for limit/offset, and Order's generated relation returns Array[Order]
for to_a. Typed calls rise 9 to 11 of 13 (offset and to_a). Unchanged
diagnostic, restored baseline, 28.658s/160404 KiB and 46.930s/500620 KiB.
Reject shared self as a general contract. A collection proxy may spawn
a plain relation. Also the generated to_a target is not its runtime owner.
Restrict the next transfer to known plain relation sites.

Run pagination_proxy.rb with the same bundle. Both operations on the
plain receiver reach QueryMethods and return Relation. Both on
Customer.new.orders reach CollectionProxy instead and return
AssociationRelation. Order is preserved in all four cases. This rejects
blind name-based transfer, not a premise restricted to QueryMethods.

## Keep the left model and join early exits

With lobsters/lobsters 264d5897677300c3bea944ac4e6aa5fa54bf1d62
as ROOT, run `COUNT_BRANCHES=1 ruby spine_exits_test.rb "$ROOT"`.
Only app/models/{search,topic,comment,story}.rb are needed. This is
a source-shape test, not a boot or coverage run. Topic.base joins
headline and merges a Story condition. The return from the final
preload still carries Topic. Topic.for_presentation takes one argument.
Its nested Story.for_presentation takes zero. The two cannot be
interchanged. Run pagination_scope_probe.rb on Shop to see why the
variadic generated wrapper cannot serve as an arity witness.

The story tail candidate is Array[Topic]. Eleven intervening uses
include merge!, joins!, order! and dup. Four returns inside the method
use invalid, which writes searched_model.none. The selector has both
Story and Comment branches. The comment search has another four such
returns and reassigns query through a model-preserving search scope.
Keep both relation targets for public methods. Join all four @results
writes: initialization, invalid, blank search and ||=. The storage
includes nil. A normal results read under these hypotheses is the union
of the two relation types and the topic array. Withdraw on an unknown
reassignment, missing scope, bad arity, foreign exit or extra writer.
Requires same-boot dispatch, normal argument completion, ordinary
synchronous iteration, standard Rails semantics, all writes and no
external mutation. Source candidates cannot be used for rename.

On 83f89f15, run spine_live.rb as above and compare both logs using
spine_compare.rb. Shop Listing uses two distinct none targets and a
third model in the array. Runtime checks exercise all three arms.
Returns 2/4 to 4/4, parameter 0/1 (public unused reason), fields 0/3
to 1/3 including two externally supplied flags. Total 2/8 to 5/8,
complete/partial/open 1/1/2 to 3/1/0. Calls 8/11 unchanged. No
diagnostics, restored baseline, 28.083s/161184 KiB and 45.865s/504576 KiB.

## Consume the memoized union

On 3177a7b8 repeat spine_live.rb with CONSUMER=1. The second fixture
adds flags and a private flag. Require both map targets, an exact match
between every element arm and the checker's observed private argument,
the generated Core literal-true contract, and a recheck of present?
dispatch. Do not specialize the public absent argument from one caller.
The two none arms may never yield. Keep their declared element types
as an upper bound; an empty sample is not evidence for removing an arm.
External array mutation, a different predicate owner or another private
caller invalidates the projection.

Methods 1 complete, 1 partial, 4 open to 5 complete, 1 partial, 0 open.
Returns 2/6 to 6/6, arguments 0/2 to 1/2, fields 0/3 to 1/3.
Block parameter separately 0/1 to 1/1. Combined 2/12 to 9/12.
Calls 11 to 12 to 13 of 16: map then present?. No diagnostics.
The synthetic flags result is Array[true], conditional on all premises.
Full runs 29.246s/161588 KiB scarp and 47.166s/507816 KiB Steep.

Run spine_alias_probe.rb on the same Shop. An external reference to a
memoized array appending nil changes flags from [true] to [true,false].
Appending to dup does not. Even a fully known set of ivar assignments
does not imply a closed element set. Withdraw both the array element
and the consumer projection on an untracked escape.

### Memo client observations

On 8a522aff run memo_elements_live.rb with the same Shop command and
memo_elements_test.rb standalone. Five closed client sequences capture
the same memo, its shallow copy, a second call and rebinding on each
side. Aliasing yields [true,false] three times; copying yields [true]
twice. The analysis tracks allocation offsets and records each binding
and append. All five answers are withdrawn on an open client set.
3.805s/75676 KiB. This measures observations, not application methods.
The input fingerprint identifies this runner, lock and predicate owners.
It is not a production boot certificate.

Track stable guard observations across later uses of the same ivar.
With memo_branches_live.rb the three pairs of concrete runs agree with
the conditional predictions. When the alias is live only on true and
the append occurs only on false, the result remains Array[true].
Unknown stability, reassigning the guard, or an unknown escaping call
withdraws the result. No claim about callers outside the closed client.
Runtime 3.631s/75608 KiB; straight sequence replay 4.597s/75752 KiB.

### Guarded yields

The spine source test now also needs app/controllers/search_controller.rb.
Keep both empty relations in the return type. A stable discriminator
shared by the producer and its client selects the materialized array
arm, and a still-empty relation cannot invoke either block. At the pinned
source's byte offsets 769 and 813 the two hypothetical yields are Topic.
This requires no discriminator change since cache creation and ordinary
public dispatch. The test supplies hypothetical witnesses; it is not a
type count. Unstable discrimination or missing none evidence withdraws
the yields. No changes to the checker or rename evidence.

Run memo_empty_live.rb in Shop. Customer.none and LineItem.none skip
both map and each; the array yields Order. A deliberately reflective
call to protected load_records makes the former yield a Customer.
The direct public invocation is rejected. Withdraw emptiness on escape.
Elapsed 4.887s/75660 KiB. This is a synthetic execution witness.

The guarded yield pass also requires a single dominating construction
in the client method, an attr_reader in the constructed class and a
unique direct write in initialize. Other methods may construct their
own objects. Reassigning the holder or writing the discriminator in
another method withdraws both sites. This does not prove immutability
across arbitrary callbacks, aliases or user-defined equality.

### Empty observations in a checker projection

On 8a522aff run spine_live.rb with EMPTY_MAP=1, then with OUTPUT_ONLY=1
also set. Run empty_map_compare.rb with the first pair of checker logs
then the second pair. The plain union causes a fresh diagnostic at
map(&:gift_wrap?) on both checkers, so reject it. Giving only the
independent normal results and retaining the original unknown rows
declaration avoids that regression but leaves map unresolved.

Instead add BOTTOM_MAP=1 to EMPTY_MAP=1. Repeat BOTTOM_MAP=1 with
CONSUMER=1 in place of EMPTY_MAP. Run empty_bottom_compare.rb on
each pair separately. Preserve the nominal empty alternatives but
intersect each with Enumerable[bot] only at the memo reader under a
closed map-only premise. Never change the general none contract.
A public reader needs a separate closed-client witness. These tests
supply it conditionally. Other operations on the same object might
expose inconsistent type arguments. No product or rename evidence.

The symbol case improves 2/9 to 6/9 declarations: 2/5 to 5/5
returns, 0/1 input and 0/3 to 1/3 ivars. Complete/partial/open
1/1/3 to 4/1/0. The map site alone adds a typed call (9 to 10
of 13). No new diagnostic. Replay 29.801s/161856 KiB and
48.806s/505664 KiB. For the explicit block, both checkers now give
Order alone at the private entry instead of Order | Customer | LineItem.
Same 9/12 including block and 13/16 calls. Replay 30.967s/161632 KiB
and 52.034s/508068 KiB. Timings overlap other tests.

ALIAS_MAP=1 with EMPTY_MAP=1 BOTTOM_MAP=1 transfers a memo read to a
copy before rebinding the original to nil. Both checkers retain the
same 6/9 and 10/13, no diagnosis, 23.906s/161924 KiB and
38.146s/506408 KiB. The observed read and two binding offsets are
385, 374 and 394. map_observation_test.rb rejects direct escape,
mutation, capturing the alias inside a block and leaking the assignment
as the method result. This checks local syntax, not caller completeness.

FORWARD_MAP=1 with EMPTY_MAP=1 BOTTOM_MAP=1 adds private collect_flags.
The copy is passed intact. Require one observed call and a one-parameter
private terminal symbol map. Carry the observed argument type with both
empty intersections across the boundary. Reject a second caller, public
entry, storage escape or nonterminal call. An intermediate expression
must not be projected as the method result. Run map_observation_test.rb
and empty_bottom_compare.rb on both logs. Declarations 2/11 to 8/11
(returns 2/6 to 6/6, arguments 0/2 to 1/2, fields 0/3 to 1/3).
Complete/partial/open 1/1/4 to 5/1/0. Calls 11/15 remain unchanged
until projecting the parameter, then 12/15. Only map gains targets.
Diagnostics zero and baseline restored. 27.026s/161460 KiB scarp,
43.728s/516732 KiB Steep. Conditional on a closed entry set.
