# Origin-sensitive comparison with the merged generator

Use constructor_set.md and relation_ids.md. Use only the generator
sources from the pinned merge. No target boot is performed.

```sh
mkdir "$r/s1main"
git archive fd208876ee2dc7127641fb8f59fb5c86fb42bba7 lib | tar -x -C "$r/s1main"
sed '/^def main /,$d' "$d/ConstructorSet.lean" > "$r/set/ConstructorSetCore.lean"
(cd "$r/set" && lean -o ConstructorSetCore.olean ConstructorSetCore.lean)
ruby "$d/constructor_origin.rb" "$r/s1main/lib" "$r/sources/proofs.json" "$r/wbfacts.json" "$r/ids" "$r/set" "$r/origins"
```

rows.json bd7b4e9554843f40c99bcfa6f3e00f746b05e2851185d98037e9ace9773cf2be

Invoke the merged singular_table with modeled flags on the 39
singular associations of the archived format 67 input. Compare the
table, separately recorded delegated builders and effective signatures.
105 table entries plus two builders, ten absent, 117/117 agreement.
351 changes to origin, flag or table membership rejected. Flipping
table presence while leaving the visible delegated builder intact
detects a case that an output-only comparison would miss.

ConstructorOrigin.origins reuses ConstructorSet.exactSet. Require
correct flag extraction, no other generators at those names, correct
generated-method provenance and RBS resolution. This checks table
selection with supplied flags. No theorem covers the merged extractor
or rendering pipeline, and no new format 69 snapshot was measured.
The four unsupported delegated create names remain absent and held
pending the separate official comparison. Keep the denominator.
