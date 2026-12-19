# Bind helper packets to compiled template bytes

Continue site_block.md in the same environment.

```sh
sed '/^def main/,$d' "$d/SiteBlock.lean" > "$r/SiteBlockCore.lean"
lean -o "$r/SiteBlockCore.olean" "$r/SiteBlockCore.lean"
ruby "$d/span_sites.rb" tmp/r91/wbfacts.json "$r/blocks.json" "$r/spans.json"
lean --run "$d/SpanSites.lean" tmp/r91/wbfacts.json "$r/blocks.json" "$r/spans.json"
```

spans.json 939339566489231aee8055f49971ba431a1db86b3593fcd194c94a4ad1a915d8

Lean reads the facts JSON, reconstructs the method wrapper and checks
88 distinct path/byte offsets including the three hostless calls.
SpanSites.token establishes equality of the bounded UTF-8 slice and
the claimed name. For 26 supplied blocks also check opening, formal
spelling, final statement and end. Of those, 25 have a frozen literal
and one assigns a nested helper result with a distinct matching site.
Reject 166 changed offsets or missing block markers.

Prism still supplies boundaries. A matching substring cannot establish
that the code executes or is outside a comment or literal. In particular
the no-bypass scan and the ERB-to-Ruby compiler remain trusted. No credit
for caller completeness, runtime lookup or typing hostless sites.
