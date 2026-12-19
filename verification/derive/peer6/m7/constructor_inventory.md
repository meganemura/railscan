# Joint input replay for direct model constants

After class_input.md use a fresh destination for each step.

```sh
d=verification/derive/peer6/m7
r=tmp/r91
app=verification/targets/writebook
curl -fsSL https://rubygems.org/gems/front_matter_parser-1.0.1.gem -o "$r/front101.gem"
for mod in ModelKeywords ExpressionInput LeafInput; do
  sed '/^def main /,$d' "$d/$mod.lean" > "$r/set/${mod}Core.lean"
  (cd "$r/set" && LEAN_PATH="$PWD" lean -o "${mod}Core.olean" "${mod}Core.lean")
done
ruby "$d/expression_input.rb" "$app" "$r/front101.gem" "$r/keywords" "$r/set" "$r/expressions"
ruby "$d/constructor_inventory.rb" "$r/keywords" "$r/all_calls/batches.json" "$r/leaf_inputs/rows.json" "$r/expressions" "$r/set" "$r/joined"
```

Expected SHA256

```
c3bac7346328104753baa5868d2db0586f2dac3acdf08a1185c3a352d262c43f  expressions/cases.json
9df4768914a64ab703a616ff3aa05a9b0b21ba83bad31443f65aa47701732c31  joined/joined.json
5eaed6e566148d6e276602c5db14bcf57af5ea7fd93b6bf58fcb337f427bec56  joined/cuts.json
```

## Four expressions

* Five same-file literal arguments flow to the test helper. Require
  no other entries and no change to the local before construction.
* The locked parser read 14 demo files. The case split sends 13 to
  Page and one to Section. Require the same glob, parser, mapping to
  each branch and no mutations. The resulting evidence stores hashes
  and types, not document contents. A numeric theme is rejected.
* The account default is an array of four records with String keys
  and String or array-of-String values. The shallow freeze does not
  prove immutability of nested objects. Require unchanged constants,
  ordinary serialization and writes. Specialize only the create!
  keyword branch for embed_providers, retaining the other signatures.
  The final tree rechecks 613 authored definitions and 616 branches.

ExpressionInput checks finite value shapes. ConstructorInventory.complete
checks the ordered unique IDs against the supplied inventory and the
appropriate component checks. Mapping from files to those IDs and proof
variants, earlier keyword inventory checks, Ruby extraction, expression
origins, RBS decoding and assumptions from the prior profiles are
external. The report is conditional on those facts and their compatibility.
It does not assert normal completion of any particular call.

The model-name subset moves from 52 to 56 of 56 (13 app, 43 test).
The original 140 sites still include 84 other receiver spellings.
These counts cannot be substituted for whole application coverage.
No additional authored slots or product claims.

Lean and Ruby recompute each single-dependency cut separately.
Removing body_writer retracts 13, permit 6, virtual 6, upload 2,
documents 2 and dispatch all 56. Cuts overlap. Completeness of
dependency extraction is assumed. The model treats each document
branch separately from the unrelated constant and helper evidence.

## Implicit error construction

Use life from json_frame.md with the matching peer semantics.

```sh
ruby "$d/factory_rbs.rb" "$app" "$r/expressions" "$r/keywords/inventory.json" "$r/life" "$r/factory_checked"
```

Expected rows.json SHA256
356119565fa6aa9499af3bb8af00582769e6cbfe5d2fabefdbb61689e3d8bafe.
13 of the other 84 sites belong to one singleton class. FactoryRbs.linked
uses Factory.sent for short circuit evaluation and JsonInit.result for
the two field writes, noninterference and later serialization. It ties
the supplied code symbol to the factory method name, checks the inferred
singleton new signature separately from void initialize, and checks
the optional description in the record result. A direct construction
may omit the description. A normal factory call supplies text.

Require factory entry with text or nil, ordinary new and class identity,
constructor binding, the modeled writes, unrelated subsequent updates
and the modeled serialization. No assertion that every invocation
returns. Exact strings in the evidence are decoded using RBS 4.3.
The pinned source matcher supplies the IR correspondence and offsets.
39 changed contracts refused. These conditional sites do not change
the primary count or prove general exception safety.

## Implicit create! calls

Use the same expressions directory as above and fresh destinations.

```sh
ruby "$d/keyword_flow.rb" "$app" "$r/expressions" "$r/keywords/inventory.json" "$r/keyword_flow"
cp "$d/Document.lean" "$r/set/"
(cd "$r/set" && lean -o Document.olean Document.lean)
LEAN_PATH="$r/set" ruby "$d/json_keyword.rb" "$app" "$r/expressions" "$r/keywords/inventory.json" "$r/wbfacts.json" "$r/json_input"
ruby "$d/effective.rb" "$r/json_input" "$r/json_input/effective"
```

- edges.json f4b3a3a35d5b0841ca03cfb155fd932458965624dfe145d4c97cf3f82a35fc5a
- schema.json a9943f60f9b40c7cca427ec4b0a60cc1ff3c83c2c51d47512fc2ebfa23d30a1f
- sig/oauth/client.rbs 457f62fec33dded6bf499cd3678da0394af60e80c69ffa35bcbecd0d6fb9ddcb

KeywordFlow.covered handles 29 named inputs at six sites given entry
types, stable locals and defaults, clock and dispatch contracts.
13 mutations rejected. JsonKeyword.input handles the seventh site
under Document.Fetch. Structural induction through arrays and object
trees establishes membership in the recursive alias for every finite
JSON input with string keys and ordinary integer/float decoding.
Require the controller slice, guards, presence and unchanged metadata.
An input of false reaches assignment in the model before validation.
Restricting to arrays loses this path. Reject ten alias or field changes.
Only the create! input changes here. Do not infer validation success,
return, all possible callers, or general JSON column shape from this.
Revoke on source, schema, grammar or contract drift. Prism, lowering,
RBS resolution and Ruby correspondence remain premises. Effective
replay 613 definitions / 616 branches. Conditional call coverage
69 → 75 → 76 of 140. Authored slots unchanged at 903/943.

## Conditional template construction

After json_input, unpack the lock's jbuilder 2.13.0. The archive SHA256
is 7200a38a1c0081aa81b7a9757e7a299db75bc58cf1fd45ca7919a91627d227d6.

```sh
curl -fsSL https://rubygems.org/gems/jbuilder-2.13.0.gem -o "$r/jbuilder.gem"
gem unpack "$r/jbuilder.gem" --target "$r"
ruby "$d/template_new.rb" "$app" "$r/jbuilder" "$r/json_input" "$r/keywords/inventory.json" "$r/wbfacts.json" "$r/templates"
ruby "$d/effective.rb" "$r/templates" "$r/templates/effective"
```

- sites.json 2de03ec023e7260c9d982901168a257f4038983e8466bb9738272af28573cec8
- contracts.json 65a17e6aee2ab698ec38b640860563f1d56500582bff63ff6591d60b6262e6fd

Reconstruct each handler expansion from raw source and compare bytes
and all 13 inventory locations. The existing untyped constant becomes
a class with a single entry profile under BasicObject through Jbuilder.
Assume an ActionView::Base instance as self, ordinary class lookup,
context retention across super, no block, no additional arguments and
the pinned handler. TemplateNew.result separates a normal allocation
from a skipped RHS with an arbitrary truthy local. No proof that the
local at the join is a builder or that a skipped call executes. RBS
synthesis and source matching remain external. Withdraw on any drift
in those assumptions. Four changed contracts refused. Effective replay
613/616. Conditional sites 76 → 89 of 140. No new authored slots.
