# Ordered helper lookup and block bindings

After view_yield.md, obtain the exact gem named by the app lock.

```sh
d=verification/derive/peer6/m7
r=tmp/r91
curl -fsSL https://rubygems.org/gems/importmap-rails-2.0.1.gem -o "$r/importmap.gem"
ruby "$d/helper_lookup.rb" verification/targets/writebook "$r/wbfacts.json" "$r/yields/links.json" "$r/callers/calls.json" "$r/importmap.gem" "$r/lookup"
ruby "$d/helper_bind.rb" "$r/yields/links.json" "$r/callers/calls.json" "$r/lookup/cases.json" "$r/bind"
```

Expected SHA256

```
4446907ff22ffb3149c468271daf34e42ef49b900701acfe1009cfb19b94afbb  lookup/cases.json
34cd32132ac565073c170caa7c62e0843cc6974333ca207d89a8d6bcfb5f1742  lookup/sources.json
294baaa42d174678fdb0fae191628299bb1a6750e10a5dcefa82bdae9c5a8ec1  bind/packets.json
```

The saved owner/helper membership test passed 25/26. Ordered lookup
passes only 16/26 on those same facts. Adding the conditional stream
parent for one template gives 17/26. Nine calls encounter an unknown
Importmap helper before ActionText. Reading the five direct definitions
in the pinned gem gives 26/26 conditional on no additional methods in
that module. The 34 contexts include alternative renderers.

HelperLookup.every permits arbitrary unknown suffixes. An opaque entry
before the first hit invalidates the claim. HelperBind.chain combines
first hit, rendered method signature and actual caller binding for each
modeled emission. The checker rejects 52 lookup and 104 link mutations.
The evidence is conditional on faithful extraction of names and
visibility, fully represented prefixes including generated helpers,
ordinary dispatch, block identity, the selected routes and stream owner
assumptions, and no unrecorded definitions or interception. The list of
26 compiled calls is not an exhaustive Ruby call graph. No rename,
product or new concrete parameter slot is certified by this test.

## Retraction granularity

```sh
ruby "$d/helper_cut.rb" "$r/bind/packets.json" "$r/poly" "$r/yields" "$r/cut"
```

The masks retain stream ancestry (1), import helper evidence (2)
and default form builder (4). Rechecking all caller packets yields
13,14,22,23,16,17,25,26 accepted sites. The script compares every
one-premise extension for monotonicity on this finite fixture.
Losing a caller's owner or prefix does not change what the callee
yields. Losing the default builder invalidates three caller links
and retracts 15 RBS lines including view copies. The remaining 10
authored block vectors still apply under their independent premises.
The cut rereads all 613 definitions and 616 branches.

Expected SHA256

```
b6a443eed4729ab42e77bb066455670f490730f137c8d8cea72f2f3e23dc8014  cut/accepted.json
eb35c7c516a554fabb4ca9a159312c25e16f2d0006eb0c8c61ecff6ba753565a  cut/certificate.json
```
