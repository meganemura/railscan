# Compare the final merged RBS with the earlier view profile

After read_formals.md:

```sh
r=tmp/r91/reqall2
export LEAN_PATH="$r:tmp/r91/host1:tmp/r91/viewproof1"
sed '/^def main/,$d' "$d/ReadFormals.lean" > "$r/FormalCore.lean"
lean -o "$r/FormalCore.olean" "$r/FormalCore.lean"
ruby "$d/raw_views.rb" "$r/merge" "$r/request/joined.json" "$r/raw.json"
lean --run "$d/RawViews.lean" "$r/request/joined.json" tmp/r91/scope_read1/scope.json "$r/chain.json" "$r/raw.json" "$r/merge"
```

raw.json 0c958dede7d2ad5cb6fdb64d2cef10746813680efc4911a21d2c7e55ebe72823

Lean reads the generated sections in 16 files and checks unique keys
against all 1501 decoded rows. Ruby independently builds effective
interface methods. Check effective spelling and return decoding for
483 projected rows. Only 252 match the earlier signature exactly.
171 differ in the block clause and 60 also differ in arguments.
All 483 have matching return alternatives. Applying any prior semantic
proof still requires its input and block assumptions in the new context.

85 sites match the non-block inputs and output, 59 exactly and 26 with
changed block clauses. atSite transports a projected normal result at
the selected method to the final alternative list. argumentsAgree
establishes agreement on input spelling outside the block. These
theorems require the checked link. They do not establish completion,
Ruby correspondence, or validity of the changed blocks. Scope is
generated single-line signatures. File enumeration, scope snapshot
and the Ruby implementation of DefinitionBuilder remain assumptions.
