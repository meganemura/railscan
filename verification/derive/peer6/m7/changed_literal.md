# Last writes in the demo manual

After replay_origins.sh:

```sh
ruby "$d/changed_literal.rb" verification/targets/writebook tmp/r91/allorigin1/authors.json tmp/r91/changedlit2.json
lean "$d/LastWriteMap.lean"
grep -E 'def self.(localize_ref_links|load_markdown_page):' tmp/r91/reqall2/merge/sig/demo_content.rbs
```

The syntactic scan of the 550 direct bodies found no literal local
Array with the selected writes. Including Hash found one site
(faa11d4a8ef0bedf137b7fe3b7c62f769c03bfbc7015bd1662a9feb6b62f3c94).
The name closure misses indirect effects and can conflate rebindings.
No general absence claim.

DemoContent.load_markdown_pages writes pages[page.leaf.slug] = page.
The final emitted localize_ref_links requires Hash[String, Page].
On every completed write assume an ordinary String slug and Page,
all alias writes known, stable key equality, no interleaving changes
through callbacks, and standard Hash behavior. A nil page cannot
complete this chain under ordinary dispatch. No assumption that nil
means deletion. LastWriteMap.pages proves inclusion after any number
of valid writes. lastOnly admits even a foreign value overwritten on
the same key before the call. A different key fails. The proof concerns
stored entries at that call boundary, not reads before it or missing
lookups. No new slot credit. Extraction of complete traces, nominal
lookup and runtime effects remain external.
