# Cross-file withdrawal

Continue alias_graph.md with the same inputs in a fresh output directory.

```sh
export LEAN_PATH="$r/alias_scope:$r/rev4"
sed '/^def main/,$d' "$d/Saturation.lean" > "$r/alias_scope/SatCore.lean"
lean -o "$r/alias_scope/SatCore.olean" "$r/alias_scope/SatCore.lean"
ruby "$d/alias_cross.rb" "$app" "$r/callback" "$r/alias_methods/cut.json" "$r/roles/final/decoded.json" "$r/cross"
```

- inventory.json 9aca1dbbf1566541806430a91ba608420a99fc470a77b125677d005e3cb60831
- slots.json 0237fe35c45829cb9c26f6a9132886d78897b1c9c4fbcbb4f5212314e80924cd

Prism reads 202 app/lib/test Ruby files. Lexical owner, side and
name match 550 unique authored definitions. Keep 63 unmatched rows,
including generated accessors. The inventory records all file hashes,
definition lines, possible edges and call offsets. Model the same
eleven changed alias users as seeds. Withhold every slot on a reached
method. These are separate sensitivity experiments on a copy.

| cumulative edge policy | edges | reached | remaining /943 | full | partial | missing |
|---|---:|---:|---:|---:|---:|---:|
| original | 0 | 0 | 903 | 586 | 24 | 3 |
| implicit and self on same owner and side | 260 | 19 | 873 | 567 | 24 | 22 |
| add constant spelling and direct construction | 328 | 23 | 867 | 563 | 24 | 26 |
| add all same-name candidates | 1215 | 207 | 577 | 383 | 21 | 209 |

New candidates include refresh_metadata_document and three scrubber
methods. AliasMask.exactSlot proves that an initially retained slot
survives exactly outside the least closed set. AliasMask.caller excludes
a lost direct dependency from any retained caller. Lean checks each
943-slot projection and rejects a stale bit and a dropped row for each.
The third policy measures name collisions. None certifies Ruby lookup,
constant resolution, inherited methods, callbacks or dependency coverage.
The original ledger, row order, extracted graph and alias seeds remain
inputs. No product or rename inference follows.
