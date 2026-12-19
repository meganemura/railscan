# Three independent refinements above a fixed base

Continue frame_inputs.md. Use fresh output directories.

```sh
mkdir "$r/viewproof"
sed '/^def main/,$d' "$d/Whole.lean" > "$r/viewproof/WholeCore.lean"
lean -o "$r/viewproof/WholeCore.olean" "$r/viewproof/WholeCore.lean"
ruby "$d/view_revert.rb" "$r/compact" "$r/context/final" "$r/fdom" "$r/retract"
LEAN_PATH="$r/viewproof" ruby "$d/revert_check.rb" "$r/retract"
```

- retract/changes.json 66e13b0d3bec297b6838b0cf61d568aa43ea839a79a7c4c0b7d7acbf7cd6c8d8
- retract/replay.json 94aeb918c508d1b2b5e70658114682fbfe7af1980d0b8ddd29e1a2267362e33a

Hold the original provider and return premises fixed. Vary additional
input evidence for refresh guards (1), content keys (2), ordered frames
(4). Rebuild and independently reread all 1501 interface entries at
each mask 0 through 7. Slot counts are 2109, 2169, 2124, 2184, 2139,
2199, 2154 and 2214 of 3733. Eight complementary masks fail replay.
ViewRevert.stale forces fallback on any missing requirement. Theorem
checked transports an entry predicate only if it holds for each base
entry and for live refinements. This does not establish those obligations
or prove that the input evidence inventory is complete. Loss of a
provider invalidates the base itself and needs a separate withdrawal.
