# Form partial inputs

After fts.md and role_replay.md:

```sh
ruby "$d/form.rb" "$app" "$r/roles/final/sig" "$r/fts.json" "$r/form.json"
lean --run "$d/Form.lean" "$r/joined/certificate.json" "$r/scope_read/scope.json" "$r/form.json"
```

72 to 75 of 88 conditional input checks. No new authored slots.
Pages, Pictures and Sections forward concrete named ivars into partial
locals on new and edit. On fresh new only @leafable is assigned by the
action, so allow nil for the named ivar. On edit assume scalar lookup,
SetBookLeaf callbacks, default inflections, unchanged state, ordinary
dispatch and the re-read Leaf::_Record#leafable union. Controller name
alone cannot narrow that union. Withdraw on additional callers, writes,
changed source or invalid contracts. The model checks both cases against
the generated formal. Site mapping, extraction and RBS decoding remain
external. Nil fits the formal but leafable.leaf can raise. No guarantee
of completion, block safety, or suitability for renaming.
