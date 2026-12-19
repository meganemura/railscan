# M3 isolated provider replay

Follow host_evidence.md, view_revert.md, frame_inputs.md and
content_flow.md. Use the pinned Rails tree from editor_options.md.
Ruby 3.4.8, Action Pack 8.1.4.1 and RBS 4.3.0.

```sh
export LEAN_PATH="$r/host:$r/viewproof"
for mode in partial expanded; do
  extra=()
  if [ "$mode" = expanded ]; then extra=("$r/rails"); fi
  dst="$r/$mode"
  ruby "$d/host_app.rb" "$app" "$r/flow/sites.json" "$r/wbfacts.json" "$r/host/grid.json.plan" "$r/steps.json" "$dst" "${extra[@]}"
  ruby "$d/host_emit.rb" "$r/compact" "$r/fdom" "$dst"
  ruby "$d/host_read.rb" "$r/compact" "$r/fdaudit" "$r/steps.json" "$dst"
done
```

| replay | SHA256 |
|---|---|
| partial/local | 63eb48cc1274e52e752e92c700e6b9bb48f564f3350ca5311526b39ae9db2e42 |
| partial/shadow | e619584320ac2cb55fb763573be94e7fcac687481848939a50b85882cd084aef |
| expanded/local | 1c250bb455d922aed3c329563d91b7a5e26e880bd75b3eed866d9386fd27c347 |
| expanded/shadow | 7fad5d9f6f1952b54c00a3d84724f3c9a6c1993eeb9236e934c4b121d25584c6 |

Reconstruct the projected module order in 30 new ActionController
subclasses. Load only helpers listed in these contexts. Loading the
whole directory also executed a Turbo patch outside these contexts,
which requires an absent TagBuilder. Preserve the full denominator.
Check actual public lookup and method equality inside each reconstructed
view_context_class. Expanded adds the pinned Action Text helper and
the application extension. Shadow prepends a replacement for
arrangement_actions on the first view class.

| profile | matches /1020 | slots /3733 | full | partial | missing |
|---|---:|---:|---:|---:|---:|
| partial |810|868|322|56|1123|
| partial shadow |809|855|309|56|1136|
| expanded |1020|1108|367|116|1018|
| expanded shadow |1019|1095|354|116|1031|

Start from the original skeleton, select existing research signatures
for admitted requests and reread all 1501 entries. HostRead.transport
preserves a predicate assuming the baseline satisfies it and witnessed
candidates satisfy it. The checker compares the chosen branches to
effective RBS, rejecting the opposite stage and a missing entry.
A baseline may be untyped, so the predicate must allow abstention.
No result proves the candidate contracts or completeness of reconstructed
contexts. Hidden ancestors, boot configuration, reference origin, state,
call domains, dictionary binding, dispatch stability and decoding remain
assumptions. No product gain. Never combine these sensitivity profiles
with the existing conditional 2214 slots.
