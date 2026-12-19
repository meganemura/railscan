# Authored definition provenance

Continue view_inventory.md and alias_cross.md. Set app to the archived
Writebook root. Run in the repository.

```sh
d=verification/derive/peer6/m7
app=verification/targets/writebook
r=tmp/r91/reqall2
ruby "$d/authored_origins.rb" "$app" tmp/r91/cross2/inventory.json "$r/merge/certificate.json" "$r/authors.json"
LEAN_PATH=tmp/r91/viewproof1 lean --run "$d/AuthoredOrigins.lean" "$app" "$r/authors.json" "$r/merge/certificate.json" "$r/merge/effective/effective.json"
```

authors.json c53ee69f2d1f13c5de79eb682b9c743fe63c318e32e9c031fc208ed5244de4c0

Check 202 file digests and the order, keys and overloads of all 613
authored definitions. Ripper agrees with the archived Prism locations
for all 550 directly matched methods. For 38 more, a single declaration
is found under ordinary macro expansion. The 21 fields cover 11 readers,
12 accessor methods, 12 shared accessor methods and 3 Markdown methods.
Assume the standard class and instance options, no competing definitions,
and the pinned ActionText::HasMarkdown expansion. grounds distinguishes
direct matches from conditional expansions. 25 require other rules.
Provenance is distinct from type coverage. Neither parser proves owner
resolution, input coverage, state invariants or post-boot identity.
