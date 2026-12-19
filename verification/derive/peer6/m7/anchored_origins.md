# Independent origin manifest for the 34 methods

Continue view_inventory.md. Use a fresh output directory for the checks.
Use the Rails snapshot specified in editor_options.md.

```sh
d=verification/derive/peer6/m7
r=tmp/r91/reqall2
v=tmp/r91/inventory4
export LEAN_PATH="$v:$r:tmp/r91/vbind1:tmp/r91/host1:tmp/r91/viewproof1"
lean -o "$v/SiteContract.olean" "$d/SiteContract.lean"
ruby "$d/ripper_origins.rb" verification/targets/writebook tmp/r91/rails "$v/ripper.json"
lean --run "$d/AnchoredOrigins.lean" verification/targets/writebook tmp/r91/rails "$v/ripper.json" "$r/request/joined.json" tmp/r91/scope_read1/scope.json
```

ripper.json acc3f0bf4a702184f5a79c18e2851a72245674639afb292dfd0d2c19ef4ab327

Ripper reads Ruby without the Prism projection or joined certificate.
43 direct definitions including aliases in the scanned class and module
bodies. 34 selected origins across 13 files, including both spellings
of rich_textarea_tag and the correct markdown_area owner. Lean checks
the selected identities against the pinned manifest, reads source lines
and the alias line, and compares the indexed method keys with sorted
provider/name demands. Reject 204 synchronized mutations across origin,
method and pool including borrowing another valid origin. A frozen
external source reference is needed because internal agreement alone
survived synchronized drift in SourceDrift.lean.

The verified theorem combines the source check with SiteContract.
The executable factors out shared scope and origin checks. Use together
with the inventory run. Ripper coverage, SHA256 utility and pinned inputs,
stable filesystem, no later method redefinition, runtime correspondence,
and extraction of body rules are assumptions. No Ruby code is executed
by the source scan. This is a version check and requires a new manifest
and fresh proof evidence on source change.

Full replay using the local archive after view_inventory.md and
predicted_pool.md (including the pinned abstract_helpers.rb):

```sh
bash verification/derive/peer6/m7/replay_origins.sh tmp/r91 verification/targets/writebook tmp/r91/allorigin1
```

Use a fresh output directory. The script also runs authored_origins.md,
source_cut.md and the prediction checks without another boot.
