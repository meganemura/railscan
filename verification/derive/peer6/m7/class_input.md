# One class input inventory

After virtual_writer.md, use the same pinned Rails source, with
activestorage, activerecord, actionview and activemodel under edSrc.
Generate the study tree outside the product.

```sh
d=verification/derive/peer6/m7
r=tmp/r91
app=verification/targets/writebook
ruby "$d/attachment.rb" "$r/edSrc" "$r/sources/proofs.json" "$r/permit" "$r/attachments"
ruby "$d/checkbox.rb" "$r/wbfacts.json" "$r/edSrc" "$r/attachments" "$r/boxes"
ruby "$d/checkbox_mri.rb"
for mod in Attachment Checkbox PermitInput BookForm; do
  sed '/^def main /,$d' "$d/$mod.lean" > "$r/set/${mod}Core.lean"
  (cd "$r/set" && LEAN_PATH="$PWD" lean -o "${mod}Core.olean" "${mod}Core.lean")
done
ruby "$d/book_form.rb" "$app" "$r/wbfacts.json" "$r/boxes" "$r/attachments/contracts.json" "$r/calls/tests.json" "$r/set" "$r/form_checks"
ruby "$d/class_input.rb" "$r/boxes" "$r/virtual" "$r/permit/rows.json" "$r/form_checks/rows.json" "$r/set" "$r/all_calls"
```

Expected SHA256

```
98082bc4c96e1071a281cb9fcdb2e2ee3038d8db68a05f2d2004301b51fb91ec  attachments/contracts.json
2b88f52e6cf78de77c2f7a24fd758e99fd924668ffe722fd2c32d80674652aee  boxes/branches.json
381804e339d8f6bdc754370ff41610cd1b47aab4e7345d9f5a65b732a42cb4a4  form_checks/rows.json
e1f3662e4b4d9e83918e23f8400bb9c7a3282f1a77d51f017f7814b909ca56b8  all_calls/batches.json
```

## Contracts and limits

* Attachment.history preserves a private proxy cache separately from
  pending changes. Four generated getters return Attached::One and four
  setter methods accept UploadedFile or nil and return a create or
  delete change. The setter call and a Ruby assignment have different
  results. The model requires normal storage and dispatch, no external
  cache corruption and uploaded files unequal to the empty string.
  Two nominal change classes are declared in a research supplement
  from pinned Rails definitions. Other attachment inputs are excluded.
* Checkbox.lastWrite follows the last ordinary write under standard
  boolean coercion and no intervening mutation. Three writers gain
  literal 0 and 1 string branches preserving the actual input.
  Reading the attribute casts it. The original boolean branches remain.
* BookForm.filtered checks the six scoped controls, including seven
  alternative themes. The separate remove_cover checkbox is top level.
  Its name is also permitted nested, but there is no matching model
  writer in the inventory. Thus the form premise matters. The upload
  filter is required for the cover. Submit is outside the nested keys.
  Accept only the ordinary form, correct key encoding, actual
  permitted parameters and declared field conversions. The isolated
  8.1.4.1 controls show that numeric input can survive permit, a nested
  extra field survives and a writer returns raw text despite a boolean
  read. These controls do not run the locked app.

## Joint recheck

ClassInput.every binds the ordered, unique source inventory to checked
routes. ClassInput.keyword covers each literal keyword against the
selected effective class overload. The first comparison rejected a
String for an optional author. For the non-nil inputs in this grammar
the comparison now uses the inner type. Three sites use Parameters.
Twenty use keyword branches including empty calls and the fixture local.
All seven app sites and sixteen test sites fit this conditional profile.
28 mutations rejected, including dropping one literal argument or theme.
The final RBS tree still checks 613 authored definitions and 616 branches.

The 23-site set is the earlier syntactic subset, not every constructor
call in the application. Pinned inventory, macro mapping, form source,
controller dispatch, actual values, RBS parsing, overload selection
and normal completion remain assumptions. The exact checks are for
input compatibility and output spellings, not a proof of successful
persistence or complete class semantics. No change to the 943 slots,
executable rename decisions, official metrics or production contracts.

## Expanding the denominator

```sh
sed '/^def main /,$d' "$d/ClassInput.lean" > "$r/set/ClassInputCore.lean"
(cd "$r/set" && LEAN_PATH="$PWD" lean -o ClassInputCore.olean ClassInputCore.lean)
ruby "$d/model_keywords.rb" "$app" "$r/wbfacts.json" "$r/boxes" "$r/all_calls/batches.json" "$r/set" "$r/keywords"
ruby "$d/class_input.rb" "$r/keywords" "$r/virtual" "$r/permit/rows.json" "$r/form_checks/rows.json" "$r/set" "$r/replayed"
```

Expected SHA256 under keywords/

```
b6e23bbb52138fa34f16664b8afdf99bc61dab42eed05261e12aa147f036e2a1  inventory.json
4b7dfbad1d404d5a810bc6f79a5e27e8ea8842b1a4621a75158f917da2c9c8ed  tests.json
f290058fdb8c3e28a25cbe3ae74e6497dc22c8ad95714dc828b87e3d8c1a3ed3  accepted.json
```

All direct new/create/create! syntax now contributes to an inventory
of 140. 84 have another receiver spelling or unresolved dispatch.
The other 56 match boot model names, including the earlier 23.
Of the 33 additions, 16 admit the literal or empty profile without
the body key. The generated Page body writer ends in an assignment
and has a polymorphic identity result. The underlying Markdown content
writer supports String. Restrict body to String in 28 parameter copies.
The effective class keyword check now accepts 26/33, all test sites.
The prior batch is byte identical, so 49/56 match conditionally
(7/13 app and 42/43 test). No assumptions about the remaining 84.
The six app expressions need richer input evidence. Symbol resolution,
writer installation, conversion, RBS decoding and class dispatch
remain external. No calls were executed to establish these counts.

## Three controller projections

```sh
ruby "$d/leaf_input.rb" "$app" "$r/keywords" "$r/leaf_inputs" "$r/set"
```

Expected rows.json SHA256
09013f00536cfceb2cea3861ac421777cada936f2a50e2a84fa4dcb65fe22dc4.
The three controller branches have effective Parameters inputs to
new. LeafInput.sound checks alternatives against the page content
writer, the image and caption writers, and the section text writers.
Require String form scalars, the pinned upload filter, and nil or
String default title. A numeric default and a lost image filter
are refused. Pages additionally require the generated writer rule
above. No extra call sites. Conditional total 52/56 (10/13 app,
42/43 test). The remaining four include a local value, two demo
calls and a constant input. No claims about general parameter values.
