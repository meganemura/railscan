# Rechecking staged call signatures in a common environment

Follow callback_tuple.md and its prerequisites. Retain all intermediate
trees. Use the repository root, RBS 4.3.0, Lean 4.36 and fresh destinations.

```sh
d=verification/derive/peer6/m7
r=tmp/r91
app=verification/targets/writebook
for mod in SitePartition Whole StructFrame; do
  sed '/^def main /,$d' "$d/$mod.lean" > "$r/set/${mod}Core.lean"
  (cd "$r/set" && lean -o "${mod}Core.olean" "${mod}Core.lean")
done
ruby "$d/final_binding.rb" "$app" "$r/wbfacts.json" "$r/callback" "$r/bindings" \
  "$r/expressions" "$r/json_input" "$r/templates" "$r/structs" "$r/scoped" "$r/press" \
  "$r/external" "$r/renderers" "$r/text" "$r/ids" "$r/count" "$r/set_launch" "$r/profiles"
ruby "$d/joint_replay.rb" "$r/callback" "$r/bindings" "$r/structs/frames.json" "$r/set" "$r/joint"
ruby "$d/effective.rb" "$r/callback" "$r/callback/shared" logger forwardable tempfile
cmp "$r/callback/shared/effective.json" "$r/callback/effective/effective.json"
```

- bindings/targets.json 7e7aab341eb807c7809ac48ea43d755fd26504f58c6cad2d6d09f3f7c753e359
- bindings/joined.json b2d20ced4f4ad651fa7b6117ca3d34f267d97c0e8ce758161f195ce06f45d217
- joint/joint.json ed7e74a5e7e741e4d042f63fdb2e2c23b473e148f715f6be586f37cb9b76da6f
- callback/shared/effective.json ec05a6a9850b69d13631fec4fd3b32f8caf13daa9b1a4ed0d11e3879cd437ff9

The immutable inventory order identifies each stage. Reparse spans
and replay nominal lookups against that snapshot and against the
combined tree with logger, forwardable and tempfile. Of 140 sites
(71 app including generated templates, 5 lib, 64 test), 139 have
named targets. A three-way singleton choice gives 141 site-target
pairs. All 338 overload entries match including order and visibility.
This counts the whole method table, not applicable overloads.
The anonymous Struct instance has only structural evidence. Its
class factory has a nominal Struct.new lookup. Recheck 613 authored
definitions and 616 branches with the same libraries. No difference.

JointReplay.locate proves a checked binding exists for every inventory
item. JointReplay.transport carries any supplied predicate over
retained expected signatures to the final nominal entries and requires
a structurally checked frame for the anonymous alternative. Seven
negative bundles fail, including a dropped receiver and a damaged
anonymous frame. The Ruby mapping from site to receiver, matching of
entries to sites, extraction, dependency sets, RBS decoder and
compatibility of all upstream semantic premises remain external.
Equality of serialized types cannot detect a change in denotation of
a referenced alias or a changed runtime lookup. Do not use for rename.
