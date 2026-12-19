# Structured query inputs

After template_reader_path.md and callback_tuple.md in the same environment,
use a new output directory. This is a fork from the callback snapshot
without the separate toggle! experiment.

```sh
ruby "$d/request_search.rb" "$r/callback" "$r/joined/certificate.json" "$r/chain.json" "$r/request"
ruby "$d/effective.rb" "$r/request" "$r/request/effective" logger forwardable tempfile
sed '/^def main/,$d' "$d/TemplateReaderPath.lean" > "$r/host/ReaderPathCore.lean"
lean -o "$r/host/ReaderPathCore.olean" "$r/host/ReaderPathCore.lean"
lean --run "$d/RequestSearch.lean" "$r/request/joined.json" "$r/scope_read/scope.json" "$r/chain.json" "$r/joined/certificate.json" "$r/request/changes.json"
ruby "$d/request_search_mri.rb" "$app"
```

- chain.json 3378ca7666e67a79f73dd76619c14b7862b39565aabc8590ec75c4584b926887
- request/certificate.json fad055185d94de0249c3fe18a221c7544e4aea6b71418c5dd0489bce6b12f13a
- request/joined.json 6d15f222583ede79e85f31f41bfaee1316963d0c9ff9c1f6f7ee26f483578f6c
- request/changes.json 2b447bd4eff48c7cd55e5bb9ac782baca3ecee4708dcc356da213b98033773f0

Widen four existing input slots, no change in count. Reuse the generated
recursive oauth_request_value alias by shape. No dependency on OAuth behavior.
matches_for_highlight terms was String. search terms, sanitize_query_syntax
terms and highlight_searched_content query were String?. Regenerate all
23 declarations including 14 shared views. Keep every result unchanged.
The copied certificate pair encodes expected values only. Require the separate
effective.rb comparison for all 613 definitions and the DefinitionBuilder
checks of all changed branches. Lean checks the 23 signatures against the
fixed methods and decoded view family. Single deletions and replacements
fail (46 controls). Template arguments 83 to 85 of 88 under this profile.

Input recursively excludes arrays containing uploads. Tag projection alone
cannot enforce this. Require finite conforming inputs, stable standard
to_s, scrub, gsub, token functions and presence, and normal dispatch
including present?, forwarding and scopes. Under these contracts normalized
proves every normally normalized tag is String or nil. The body can still
raise. MRI probes 11 values and a bad to_s. They do not prove those contracts.
Keep prior premises for normalized search, SQLite, whole-word matching
and sanitization. Require simple_format to return a String subtype, a valid
@leaf and the nested sanitize_content result. Source extraction, alias
decoding, preservation of state, broad input dispatch and actual view
inclusion remain external. Withdraw on any failed premise. Keep three
hostless calls open. No production or refactoring approval.
