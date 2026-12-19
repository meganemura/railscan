# Alias closure behind unchanged signatures

Run joint_replay.md at this revision to also collect graphs.json.
Keep the mutation directory separate from all research signatures.

```sh
ruby "$d/alias_cut.rb" "$r/bindings" "$r/callback" "$r/alias_mutant"
ruby "$d/alias_authored.rb" "$r/expressions" "$r/callback" "$r/alias_mutant" "$r/alias_methods"
```

- bindings/graphs.json 94ddd74033767f597d92b4290a585fd584f95c2e553dc7c13c2ca9da372ad9ec
- alias_mutant/pairs.json 8283aaab7d2321a6bf5da906bec84c5a65c5ee4c963a208d1d1848aad04f32d2
- alias_mutant/cuts.json 77344b27b43e6c8432a52bc53e00b3d2a52cdbb8b2d7b220874ccc6f551475ab
- alias_methods/pairs.json a90e936becbcff3971f1a2bb4bb9e1d2bbf5e76f8379a04a91a9afc35b10ce03
- alias_methods/cut.json a41324a030f1281f64a1494d1f113719080cb215bd956b1b38685cd9906fad80

Traverse effective RBS method types directly. Re-parsing printed
methods failed on five generic shapes including unchecked variance.
Reject aliases with type arguments. Preserve visited nodes even for
recursive references. Compare all 141 site-target pairs to each
stage and all 613 authored methods to the expressions snapshot.
Eleven pairs use six distinct aliases. Twenty-six methods use three.
Dropping any of the 26 node occurrences from both sides of a site
comparison still fails the closure check. Removing bool from a copy
of the recursive JSON alias changes no printed method type. Two site
pairs and eleven authored declarations now fail alias comparison.
These counts describe affected references, not runtime type errors.
Withdraw dependent proof claims pending recomputation. Propagation
through the whole call graph remains open.

AliasGraph.preserved and revoked cover any finite path through supplied
edges, including repeated recursion. Require correct RBS traversal,
name resolution, serialized body fidelity, class and interface semantics
and linkage to the actual code. No denotational equivalence theorem
or proof that every dependency was extracted. No change in coverage.

## Partial propagation to local callers

Use rev4 containing Body.olean from the earlier replay and the
authored ledger from role_replay.md.

```sh
bash "$d/call_scope.sh" "$r/rev4" "$r/alias_scope"
LEAN_PATH="$r/alias_scope:$r/rev4" ruby "$d/alias_dependents.rb" "$app" "$r/callback" "$r/alias_methods/cut.json" "$r/impact" "$r/roles/final/decoded.json"
```

- impact/rules.json 0076a3b0187640e0a7457614b35fac185a437337e05085844e59524888e845ba
- impact/impact.json 58c265627cb20f3be801d32a5e85ac26002281bdda552b2928f841a507c03b52
- impact/withdrawn.json 5ea01bee6dfd28fc5b3f6e5082ad79b948b7b224e93fb878e7d4bff83dbd17d3

Treat a changed alias as a seed and a local call as a possible
dependency. Scan only the three defining files of the eleven seeds.
Of 58 definitions scanned, collect 51 distinct implicit or self
edges with the same owner and method kind. Saturation.traceExact
validates the least closure for these supplied edges. Four inconsistent
traces fail. Withhold all slots of 11 direct and then 8 additional
methods in the mutation experiment. At fixed 943 slots, 903 → 883 →
873 remain. Complete/partial/missing change from 586/24/3 to 575/24/14
to 567/24/22 at fixed 613 methods. No base declaration is changed.
The mask is a research estimate. Cross-file calls and other dispatch
forms may add dependencies. Local edges can include unused results.
No safety conclusion for unmasked declarations follows.
