# Scanned chunks in the test transport

After view_yield.md run

```sh
d=verification/derive/peer6/m7
app=verification/targets/writebook
ruby "$d/scan_yield.rb" "$app" tmp/r91/yields tmp/r91/chunks
ruby "$d/document_flow.rb" "$app" tmp/r91/chunks tmp/r91/docs
```

Expected SHA256

```
724afbb10fa1893fa188d5f0125bba11f861784cb637759bc84a6cf319bbb292  chunks/certificate.json
b7a29b0529795eabf0b3a57141c210ab1b0be0650f7f2003e2a432a59e3d485b  docs/facts.json
```

The response read_body block gains a String argument. Optionality
matters because empty input can return without invoking any block.
The effective RBS pass checks 613 definitions, 616 branches. Combined
with the view alternative, unknown block argument vectors fall from
608 to 596. This test helper is not a production call or a primary
slot gain. The 564 frame-independent candidates in block_frame.md
are disjoint from this explicit yield.

The scan of 202 files finds 34 registration sites. Four use literal
text, two JSON and 28 omit body. A keyword splat is limited to eleven
hash literals with no body or code keys. DocumentFlow.invariant covers
the empty store and arbitrary repeated registered overwrites. Missing
keys fall back to empty text. DocumentFlow.chunks composes that fact
with ScanYield.arguments for every observed prefix, even if a block
escapes early. ScanYield.result separately requires no escaping break.

Assume standard string interpolation and JSON, reflection-free access
to the document store, faithful fetch and response initialization,
no subsequent mutation of the response field, ordinary no-capture
String#scan and a private iteration array. The scan identifies direct
documents sends, without proving no aliases. The isolated MRI probe
replaces the body through the public writer and makes a false chunk
observable. It also demonstrates break returning false. These refute
unconditional application of the profile. Do not infer a universal
Struct API or a network transport contract.
