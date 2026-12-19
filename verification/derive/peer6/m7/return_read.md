# Independent read of canonical return alternatives

Continue bound_read.md. Use the same LEAN_PATH.

```sh
sed '/^def main/,$d' "$d/BoundRead.lean" > "$r/host/BoundCore.lean"
lean -o "$r/host/BoundCore.olean" "$r/host/BoundCore.lean"
ruby "$d/return_read.rb" "$r/joined/certificate.json" "$r/return_read"
```

- stale.json f504945359e6951eb8d6dfa387cc6d1ec3172529b2300206e5659166c49a5e51
- narrow.json 49f749e6433276fc343edd2b88aa6021ca0349f93317ba42f28ff63cb4b3fa00

A counterexample to relying on producer and decoder agreement alone:
change both canonical signatures at index 53 from optional String to
String but leave the previous tags. BoundRead accepts because the tag
binding was an external obligation. ReturnRead independently recognizes
the five supported canonical result forms and refuses this input.
With nil removed from the tags too, the normal return obligation fails.
The original passes. Use ReturnRead as the final check of this profile.

The inclusion theorem applies to entries outside the baseline set.
The replay checks that this is exactly 483 distinct entries. It ties
the returned tags to the canonical result syntax. This is a restricted
read of already parsed RBS, not an RBS parser. Trust the baseline,
canonicalization, application of type aliases and the interpretation
of the primitive result types (including SafeBuffer as a String).
The original assumptions on the host inventory, model and calls remain.
