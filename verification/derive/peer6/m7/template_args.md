# Conditional argument admission at 88 helper sites

After scope_read.md use the same LEAN_PATH and the authored ledger from
branch_exit.md. Use fresh output directories.

```sh
ruby "$d/callback_state.rb" "$app" "$r/wbfacts.json" "$r/roles/final/decoded.json" "$r/state"
sed '/^def main/,$d' "$d/CallbackState.lean" > "$r/host/CallbackCore.lean"
lean -o "$r/host/CallbackCore.olean" "$r/host/CallbackCore.lean"
ruby "$d/template_args.rb" "$r/wbfacts.json" "$r/host/grid.json.plan" "$r/joined/certificate.json" "$r/scope_read/scope.json" "$r/roles/final/decoded.json" "$r/args" "$r/state/states.json"
```

- state/states.json 53c6b9b5c63f3b6e1802f8df26b57a8cb3036b87cea519c90b8b2f79ae3ddccb
- args/ledger.json 28d1337165939042a9c44ff99961cfd75c22a45304ab6fdd988f08c3be35bc5f
- args/samples.json 7837176b32828b1087429931ce9feeddd4e04350c52bce79a46e5324b676303a
- args/negative.json e875123e76182ec31ec19a29ed9b3d7d7ce3a9b3adcd92fb5fb8b1ab4401b659

Keep 100 templates, 96 compiled. Count only the 88 direct calls
identified in template_cut.md as the denominator for this separate
metric. No arguments or literal inputs give 41, constant identities
alone add zero. Route and token premises give 51. Controller state
gives 58 and partial locals give 66 in 31 templates. Block effects
are additional obligations for 21 of the 66. No change to authored
or interface coverage. All 442 malformed controls fail.

CallbackState.reached requires successful scalar lookups and models
unknown writes by dropping both fields. The seven selected templates
have 13 supplied default-action paths, including inherited actions.
The experiment explicitly assumes all other callbacks, dynamic ivar
writes, actions and render steps preserve the selected fields. Exclude
extra render paths. PartialLocal checks every listed parent passes
the corresponding ivar and assumes no rebinding. Unqualified local
reads in compiled templates need Rails local binding. TemplateArgs
checks required slots, tag inclusion and host coverage for the selected
signature. Trust Prism extraction, origin mapping, RBS parameter decoding,
route contracts, controller dispatch and nonlocal block behavior.
An untyped keyword rest gives no permission for supplied values.
