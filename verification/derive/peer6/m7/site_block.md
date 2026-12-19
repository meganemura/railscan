# Reconnect the supplied block to its emitted declaration

After raw_views.md and block_result.md:

```sh
r=tmp/r91/reqall2
export LEAN_PATH="$r:tmp/r91/vbind1:tmp/r91/host1:tmp/r91/viewproof1"
for x in BlockResult RawViews; do
  sed '/^def main/,$d' "$d/$x.lean" >"$r/${x}Core.lean"
  lean -o "$r/${x}Core.olean" "$r/${x}Core.lean"
done
ruby "$d/site_block.rb" tmp/r91/{wbfacts.json,host1/grid.json.plan,targs5/ledger.json,br2/tails.json} "$r" "$r/blocks.json"
lean --run "$d/SiteBlock.lean" "$r/request/joined.json" tmp/r91/scope_read1/scope.json "$r/chain.json" "$r/raw.json" "$r/merge" "$r/blocks.json"
```

blocks.json 0cc9cbfb3342b9524578d57911089e9c3782ed365f51310c11f79df0704791f4

Of the 85 admitted sites, 59 retain identical signatures and one
auto_submit_form_with omits the block. Recheck 25 supplied blocks
against the printed final method line and the host evidence for the
selected method. Reject 75 controls removing a witness, permitting
a bypass, or removing the printed copies. Preserve three hostless
sites, including the remaining supplied block, as unresolved.

Old caller evidence for leaf_nav_tag had only host 15. Inherited
hosts 19,20,23 also need a lookup. SiteBlock.atHost requires a current
pool entry with the same origin at each requested host. The old caller
list is diagnostic only. Given ViewYield.Emit, printed binds the exact
line and bind establishes local argument binding. BlockResult.result
still needs the normal RHS and no-bypass premises from block_result.md.
The old host evidence and new pool are reconstructed, not live Ruby.
Assume the same body across eligible hosts and stable nested dispatch
in each state. Ruby pairs the site and tail by path, offset and selector.
The checker cannot detect a fabricated source-to-packet pairing.
