# Virtual writer boundary

After constructor_input.md, include the pinned Rails activemodel tree in edSrc.

```sh
d=verification/derive/peer6/m7
r=tmp/r91
app=verification/targets/writebook
sed '/^def main /,$d' "$d/ClosedInput.lean" > "$r/set/ClosedInputCore.lean"
(cd "$r/set" && LEAN_PATH="$PWD" lean -o ClosedInputCore.olean ClosedInputCore.lean)
ruby "$d/virtual_writer.rb" "$app" "$r/edSrc" "$r/wbfacts.json" "$r/inputs" "$r/calls/tests.json" "$r/set" "$r/virtual"
```

Expected SHA256

```
497ea36426ad45c35bd4425229a0da7b228c76570804dfa83a135021fdd29a2d  sites.json
31de038c4acef49b294bdfd51588386656b315ad82886cf34de8c187c75da5f9  sig/user.rbs
```

The boot inventory and macro identify three public writers. Only
String input is selected. The derived writer's empty string branch
returns nil and preserves the old field. The normal transformation
and backing writer are assumed to produce String and optional String
respectively. Ordinary accessors return their argument. No conclusion
about nil inputs, parsing or hidden writes. VirtualWriter.normal proves
the output and state alternatives in that model. partition separates
ordinary attribute evidence from the virtual contract. No synthetic
database column is added. The record projection still requires closed
keys and actual values satisfying the proposed atom types.

Three generated writer inputs and returns plus 84 key occurrences
across 28 effective signatures. The 84 are copies of three rules,
not additional independent discoveries. 613 definitions and 616
branches reread. Input compatibility rises from 15 to 19 of 23
class calls. All four additions are test sites. Disabling or corrupting
the contracts gives the original 15. The source test does not prove
class dispatch or successful persistence. No product or primary gain.

## Permit, merge and a local

```sh
sed '/^def main /,$d' "$d/VirtualWriter.lean" > "$r/set/VirtualWriterCore.lean"
(cd "$r/set" && LEAN_PATH="$PWD" lean -o VirtualWriterCore.olean VirtualWriterCore.lean)
ruby "$d/permit_input.rb" "$app" "$r/virtual" "$r/set" "$r/permit"
```

Expected rows.json SHA256
32e69fee0f3cf82e0027b2d4fc821031fb7d4333590d2275c63373f108c93f93.

Two app routes use the same permit list. PermitInput.direct and
permitted cover every subset of those fields and repeated administrator
role merges under string inputs, ordinary filtering and explicit
dispatch assumptions. permit does not guarantee string values.
The existing create! overload accepts Parameters. Add a research
User.new overload following the forwarded Parameters branch of
FirstRun. Its RBS spelling cannot enforce closed keys or permission.
Normal allocation and the result intersection are separate premises.
The direct hash alternative to FirstRun is not a Parameters value.
An independent fixture comparison requires successful fixture lookup,
unchanged String uid across the intervening call, and standard reader.
The three conditional matches give 22/23 including the original 19.
Eight corrupted inputs rejected. No whole program claim.
