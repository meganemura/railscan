# M3 source identity through effective read-back

Continue host_app.md in a fresh directory, using the same LEAN_PATH.

```sh
CHECK_ORIGIN=1 ruby "$d/host_app.rb" "$app" "$r/flow/sites.json" "$r/wbfacts.json" "$r/host/grid.json.plan" "$r/steps.json" "$r/source" "$r/rails"
for name in OriginPool HostRead; do
  sed '/^def main/,$d' "$d/$name.lean" > "$r/host/${name}Core.lean"
  lean -o "$r/host/${name}Core.olean" "$r/host/${name}Core.lean"
done
ruby "$d/origin_read.rb" "$r/source" "$r/expanded/local.replay"
(cd "$r/source" && sha256sum *.origin | sha256sum)
```

Manifest sha256 53a812e35a18acf7586119be48cf640b46b3fb210a67533ec6fc460397302450

The first name-only match failed on markdown_area. The extension
contains separate helper and form builder definitions. Follow lexical
owners and separately record the original name of the pinned alias.
Compute the expected owner, name, original name, digest and line from
source. Compare with public method identity and reflection in the same
process. All 34 definitions match on 30 reconstructed classes. Check
the 483 projection decisions independently in Ruby plus HostPool and
with OriginPool. Changing each field or deleting the observation for
one alias leaves 468 projections. The fixed 1501-entry read passes
with matching origins and fails with missing or wrong alias evidence.

OriginPool.linked requires an actual matching source record for each
requested host. OriginRead.transport carries an entry predicate into
decoded RBS given the original baseline and linked candidate contracts.
A digest of the current file does not establish the bytes loaded earlier.
Source selection, lexical resolution, alias mapping, the trusted request
list, method comparison, boot state, contract validity and RBS decoding
are still assumptions. No type or product count changes.
