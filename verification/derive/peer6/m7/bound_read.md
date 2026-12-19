# M3 combined conditional return certificate

Follow view_snapshot.md, branch_exit.md and exit_flow.md. Keep the
host and viewproof directories on LEAN_PATH.

```sh
for n in OriginRead ExitFlow BranchExit; do
  sed '/^def main/,$d' "$d/$n.lean" > "$r/host/${n}Core.lean"
  lean -o "$r/host/${n}Core.olean" "$r/host/${n}Core.lean"
done
ruby "$d/bound_read.rb" "$r/snap" "$r/expanded/local.replay" "$r/flow-exit.json" "$r/branch/cases.json" "$r/joined"
```

joined/certificate.json sha256 d0902207b95811fc6487bf480772950ccc0e0497e34d794baebfdbb2faa65685

BoundRead.certified checks the complete ordered list of 1501 decoded
entries. Each is either its baseline, or a candidate with a matching
source at the requested method index, a matching observation per host
and inclusion of every modeled result in the decoded tags. The 483
projected results share 32 instruction arrays and two branch summaries.
The remaining 1018 stay at baseline. Only these 483 **return** slots
have this conditional result proof. The 625 other credited slots in
this isolated profile are inputs. Six negative cases cover a stale
origin, shifted method table, missing declaration, removed nil, jump
past a producer and missing branch premises.

The digest-pinned adapter binds the row names and tag lists to the RBS
parse. It is trusted, as are instruction lowering, the dictionary of
method identities, applicability of the contracts at all reachable
calls and the assumption that the reconstructed hosts represent actual
lookup. Baseline entries need no type justification in this theorem.
No unconditional app or product guarantee follows.
