# Private sends and view declarations

After replay_origins.sh and request_replay.sh, with fresh send1:

```sh
r=tmp/r91
d=verification/derive/peer6/m7
ruby "$d/inner_send.rb" "$r"/{wbfacts.json,allorigin1/predicted.json,reqall2/merge,inner2.json}
ruby "$d/send_views.rb" "$r"/{wbfacts.json,reqall2/merge,inner2.json,send1}
lean --run "$d/InnerSend.lean" "$r"/{inner2.json,send1/refs.json}
sha256sum "$r"/send1/{sig/_views.rbs,refs.json}
```

WB format 67. Output hashes 73b018c5021fc4ccb9c150c1cd9fe2435b72dc99061cb22cd794c0e7fab3c791
and 7aa4c94b419cfbc91851a053b2997cd0e42275fa46aeb6020dcd13adde87b291.
Separate projection denominator, all 687 direct def lines in _views.rbs.
0 to 153 conditional results (22.27%), including 32 shared, 534 open.
Example signed_in? changes from dynamic splats and return to
`(*bot, **bot) ?{ (?) -> untyped } -> bool`. No block precision credit.
No new authored method or product credit.

Assume the predicted wrapper runs with standard send and the indicated
controller, with admissible packed args (no arguments and an optional
block), correct environment and stable lookup. Traverse app facts in
prepend, local, include, superclass order. Assume no missing earlier
entry, undef, reordered repeated module or singleton interception.
Compare the first hit to RBS DefinitionBuilder, private visibility,
direct definition and outer return. Rebuild every changed public view
method. Shared membership assumes complete template owner sets using
lib/sigfactory/templates.rb view_class naming. Ruby checks serialization,
origin joins and RBS interpretation. Lean checks first hit and return
equality plus every listed host. preserves transports a separately
required inner normal-return invariant to the post-state. Neither Ruby
execution nor any of the five inner bodies follows from matching RBS.
Any premise change requires fresh evidence. An earlier override keeps
the wrapper untouched and breaks the send. Removing one host/name
withdraws 1–7 results (265 incidences over 121 deletions).

## Controller APIs and optional flash history

Use ctx2 from context_replay.md. Keep sendapi1 and sendflash1 separate.

```sh
ruby "$d/api_views.rb" "$r"/{wbfacts.json,ctx2/open/view.json,send1,inner2.json,sendapi1}
lean --run "$d/InnerSend.lean" "$r"/sendapi1/{api,refs}.json api
ruby "$d/api_views.rb" "$r"/{wbfacts.json,ctx2/open/view.json,sendapi1,inner2.json,sendflash1,ctx2/history/history_inputs.json} verification/targets/writebook
lean --run "$d/InnerSend.lean" "$r"/sendflash1/{api,refs}.json flash
```

Every one of 15 _View copies per method must agree with the pinned
API ledger. Require a public helper entry, absence of direct app
definitions along the modeled path and assume standard framework
selection at its end. The terminal hit represents an API axiom.
Its source hashes and premises are in api.json deps. No claim
of framework source equivalence or argument safety for dynamic splats.
Ten methods add 380 conditional results (533/687). The second pass
adds 76 (609/687), only for RequestHistory.normal initial and write
conditions. history.json records the direct scan and external-write
exclusion. A carried external notice string invalidates the nil rule.
Retract both flash methods if closed history is lost. Use the first
output to omit those two changes in _views.rbs. Earlier _View
interfaces retain their own flash assumptions in both trees.

## Joint replay and independent denominator

Inputs as above plus ctx2 from context_replay.md and two Rails files:

```sh
base=https://raw.githubusercontent.com/rails/rails/439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7/actionpack/lib/abstract_controller
curl -fsSL "$base/caching.rb" -o "$r/cache_abstract.rb"
curl -fsSL "$base/caching/fragments.rb" -o "$r/cache_fragments.rb"
bash "$d/replay_sends.sh" "$r" "$r/sends1"
```

CacheResults models normal callback outputs, standard filter_map and
one-level expansion, then compact! and return of the original fresh
array. Arbitrary nested arrays or false can survive in the key. The
array constructor is useful but gives no precise element type. Assume
all represented elements are Ruby BasicObjects and standard framework
and Array behavior. The executable Ruby-to-model link, conversion side
effects and RBS semantics remain assumptions. Cache adds 78 conditional
array returns. Count 609 non-array projections separately.

The final _views.rbs SHA256 is
0350f3dd9a33c4c7c2ffdc14dcada1d7ddcd7d56a78934ffa0db2e25abe6c347.
All 687 direct returns are conditional projections of 19 helper names,
including repeated copies, not 687 newly typed app methods. 848 files
compared, only these lines change. Rebuild all effective signatures
for the 613 authored definitions and compare to the merge snapshot.
Read all 687 view signatures again including owner, visibility and
branch shape. No claim about inherited interfaces or template calls.

Independently enumerate 37 host facts (six empty) and eight multi-owner
template sets. Take method intersection for shared views, including
every owner. SendDomain.required and supported connect each demand to
evidence. Duplicating one host in place of another in every shared
declaration keeps 1191 edges and passes per-row checks but violates
144 demands. InnerSend.projected transfers a supplied dispatch and
normal-result proof for any admitted host. It requires the very same
packed input and post-state, plus a correct runtime link for the
chosen name, host and path. No proof of Prism, facts completeness,
RBS parsing, actual dispatch or closed history is inferred.

## Withdrawal replay

```sh
s=$r/sends1
ruby "$d/send_cut.rb" "$r/reqall2/merge" "$s" "$s/cuts"
LEAN_PATH="$s" lean --run "$d/SendCut.lean" "$s/joint/cert.json" "$s/joint/refs.json" "$s/cuts/cases.json"
ruby "$d/open_flash.rb" "$s" "$r/ctx2/open/view.json" "$r/noflash1"
ruby "$d/effective.rb" "$r/noflash1" "$r/noflash1/effective" logger forwardable tempfile
cmp "$r"/{reqall2/merge,noflash1}/effective/effective.json
```

SendCut.exactCut proves both directions for arbitrary evidence filters
by host and name. Ruby rebuilds and parses all 16 group combinations
and 31 individual host removals. Lean checks every activity vector.
Host losses are 2–126 rows. Case 15 restores the original bytes.
The cases concern the direct projection only. Case 4 removes 76 flash
results but leaves 30 earlier interface copies outside that file.
open_flash.rb also restores those 30, checks effective interfaces,
re-reads all 687 direct returns (611 conditional), and preserves
the 613 authored signatures. The extra 30 are a separate denominator.
Consumers of flash in downstream analyses still require invalidation.
The host/name dependency map, parsed observations, source closure and
the runtime assumptions above remain outside exactCut.

## Name resolution is a separate gate

```sh
curl -fsSL https://raw.githubusercontent.com/rails/rails/439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7/activesupport/lib/active_support/string_inquirer.rb -o "$r/si.rb"
bash "$d/send_validate.sh" "$r" "$r/validate1"
```

RBS 4.3.0 validate with logger, forwardable and tempfile reports 65
baseline errors, 103 each after projection (38 new missing
StringInquirer references). Require the separately generated api/
declaration alongside sig/ for this experiment. It supplies the
nominal Rails subclass only. With the same API input in each arm
there are 48 identical error headers across all three, including
SafeBuffer and Minitest. The comparison script expects validation
failure and rejects changed diagnostics. The trees are research
artifacts and still fail full validation.
