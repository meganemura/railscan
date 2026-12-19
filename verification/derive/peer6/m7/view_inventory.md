# Final view inventory

Continue request_merge.md and block_result.md. Use a fresh output path.

```sh
d=verification/derive/peer6/m7
LEAN_PATH=tmp/r91/vbind1:tmp/r91/host1:tmp/r91/viewproof1 bash "$d/view_inventory.sh" tmp/r91/{reqall2,inventory,wbfacts.json,host1/grid.json.plan,targs5/ledger.json,br2/tails.json,scope_read1/scope.json}
ruby "$d/editor_default.rb" tmp/r91/rails
```

- raw.json.named acba090a094ea71791a5a81468657174406d0d36897bd1947895d7d2433ffc5e
- raw.json 0c958dede7d2ad5cb6fdb64d2cef10746813680efc4911a21d2c7e55ebe72823
- blocks.json 0cc9cbfb3342b9524578d57911089e9c3782ed365f51310c11f79df0704791f4
- spans.json 939339566489231aee8055f49971ba431a1db86b3593fcd194c94a4ad1a915d8

Compare raw method lines to named effective definitions independently
of declaration order. Reject deletion, duplicate and stale signatures.
The 1501 exact signature matches concern spelling within the final
generated snapshot. No earlier signatures are substituted into this
comparison. The separate intermediate-to-final comparison checks
483 return profiles. Only 252 match fully across these snapshots.
No product claims. See read_formals.md, raw_views.md, site_block.md,
span_sites.md and editor_readback.md for assumptions and exclusions.

SiteContract.verified combines the scope and site checks executed by
RawViews.load and SiteBlock. For each success the same reconstructed
call supplies required arguments and admits all actual tags. Each host
has a matching public origin. A supplied block has a checked witness.
The emitted result admits every normal exit of the selected rule.
This does not infer the runtime inputs from signature spelling.
Require the template, host, argument, block and execution premises of
the component replays. The raw string is the file line selected by the
runner. IO parsing and the connection to Ruby execution are outside
this theorem.

Run SourceDrift.lean with the same five arguments as ViewInventory.lean
and the generated core modules on LEAN_PATH. A change at host 15 alone
invalidates 13 rows. Changing the expected origin, alone or together with
all host entries, invalidates 14. Changing all three copies including
the method digest together passes BoundRead.accept. The file pin in
raw_views.rb is essential. Internal agreement cannot verify source identity.
