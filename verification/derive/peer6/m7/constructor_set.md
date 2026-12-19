# Singular association constructor inventory

Start after optional_emit.md. Use the locked Rails checkout
439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7 including activestorage
and activerecord under edSrc and activestorage under rails.

```sh
d=verification/derive/peer6/m7
r=tmp/r91
app=verification/targets/writebook
ruby "$d/constructor_set.rb" "$app" "$r/rails" "$r/edSrc" "$r/wbfacts.json" "$r/combined" "$r/set"
ruby "$d/constructor_sources.rb" "$app" "$r/edSrc" "$r/wbfacts.json" "$r/set/sets.json" "$r/sources"
ruby "$d/constructor_compare.rb" "$r/sources/proofs.json" simulation "$r/wbfacts.json" "$r/set" "$r/compare"
```

Expected SHA256

```
2ad45285c94348bce072c815de1e5bae26ca44b4d40033f87e304b23dde34808  set/sets.json
cbd34df8df1020254170121538b8b52acc599a278a8ac55b9f98e03a1bc22e56  sources/proofs.json
```

The 67 snapshot lacks a polymorphic flag. A nil target alone is
insufficient. ConstructorSet.exactSet compares the effective public
method set to the union of singular association constructors and
the explicit delegated builder. Assume those two rules are exhaustive
at each name, actual macro and options correspond to the evidence,
and no overriding or hidden methods intervene. The theorem does not
prove argument or result types, the source extractor or product code.

Four pinned polymorphic origins give 6/12 matches before and 12/12
after removing three record constructors each on ActionText::Markdown
and ActiveStorage::Attachment. Build methods on Leaf and Edit stay.
The other 105 are initially unknown. The intermediate all-plain
assumption applies only to those 105. The source replay replaces it
with 19 belongs_to, 2 delegated_type, 9 has_one, 8 attached projections
and one markdown projection across the full 39 associations. The
direct macro scan rejects splats and unknown polymorphic options.
Concern installation and expansion of attached and markdown methods
are explicit premises. Results are 111/117 before and 117/117 after.
With source evidence removed all 117 are withheld. These include
negative facts. No increase to authored slots. 613 definitions,
616 branches rechecked.

Simulation synthesizes flags from the expected inventory, and tests
39 flipped and 39 null flags. For the integrator's matching snapshot
use returned instead of simulation, the actual facts 69 and a root
containing sig/. The report preserves file hashes and differences
in origin and type, even when presence matches. Inspect those changes
separately. The check rejects a different inventory. The research
comparison is not a product measurement.
