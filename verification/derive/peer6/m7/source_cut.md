# File origins and conditional retraction

Continue authored_origins.md and alias_cross.md. Run those checks
first to validate the current tree and signatures. Use the locked
Rails sources specified in namespace_cache.md and editor_options.md.

```sh
app=verification/targets/writebook
d=verification/derive/peer6/m7
r=tmp/r91
v="$r/inventory4"
export LEAN_PATH="$v:$r/viewproof1:$r/alias_scope1:$r/rev4"
ruby "$d/macro_sources.rb" "$app" "$r/rails" "$r/authors1.json" "$r/sources1.json"
sed '/^def main/,$d' "$d/AuthoredOrigins.lean" > "$v/AuthorsCore.lean"
lean -o "$v/AuthorsCore.olean" "$v/AuthorsCore.lean"
lean --run "$d/OriginClosure.lean" "$app" "$r/rails" "$r/authors1.json" "$r/sources1.json" "$r/fullorig1.json"
ruby "$d/source_cut.rb" "$r/fullorig1.json" "$r/cross2/inventory.json" "$r/rolefull2/final/decoded.json" "$r/maskall1.json"
sed '/^def main/,$d' "$d/AliasMask.lean" > "$v/MaskCore.lean"
lean -o "$v/MaskCore.olean" "$v/MaskCore.lean"
lean --run "$d/SourceCut.lean" "$r/fullorig1.json" "$r/maskall1.json"
```

Use the authored_origins.rb result as authors1.json. SHA256:

- sources1.json 5ce3e690906db0194b4db8799c4d22cf931b10cea83eba03f165211d69d18bef
- fullorig1.json 474171ebffd3749d5483816decb1bbf5f7d84e88a8af5ffc8f0f88b2546b548c
- maskall1.json 1eea68be750fba4d049fe97b20a76a26762b5c297299a1000f7724ed8b0de029

The remaining 25 provenance candidates are five helper methods, four
delegations, three positioning methods, one Struct block definition,
five external direct methods, two tag helpers including one alias,
and five engine namespace methods. Join only when unique, disjoint
from direct matches and simple macros. Check the pinned lexical sites
and owner/side/selector. Expansion is conditional on ordinary concern
installation, constant resolution, no pre-existing namespace methods,
the Active Record load hook, no subsequent shadowing and standard DSL
behavior. This finite recognizer does not prove these premises. Keep
all 613 keys, including 18 with multiple explicit source dependencies.
Other library, scheduler and runtime dependencies may be absent.

For each of 120 directly referenced files, check four reachability
policies on the same 943 slots. Direct loss ranges from 1 to 41 of 903.
Same-owner edges change one case, adding constant edges changes 13
versus direct, and name-only overlap changes 78 versus direct, up to
356 lost. These 480 scenarios test graph sensitivity. Name overlap
is not proof of dispatch. Exactness is relative to supplied edges
and the source and mask inventory. Any real change requires fresh
source and caller extraction. Prior ledger statuses are reused only
for counting. No change to type coverage.
