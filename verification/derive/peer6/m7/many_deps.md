# Combined collection withdrawal

After running assoc_deps.sh and assoc_many.sh on the same output directory:

    bash verification/derive/peer6/m7/many_deps.sh tmp/r91/cert.I76NX9Dw

The pinned graph has 783 rules over 782 members. Add 182 disjoint
collection heads for a total of 965 rules over 964 members, including
two auxiliaries. Every added rule depends on its own binding and local
obligations. ID readers and record writers also require their respective
global and per-site conditions. Do not assume a cache bound from a
successful test. Site keys and slot order are checked against the parsed
artifact and the old prefix is compared in full.

ManyDeps.conservative proves that old derivability is unchanged if no
old dependency refers to a new index. This is a property of the supplied
graph. If a new source extraction finds such a dependency, recompute the
graph. ManyDeps.outcome links derivability at a uniquely bound new slot
to normal result containment in the collection model. It assumes the
slot identity and the operational contract. The executable still trusts
external source, effect and schema evidence.

367 scenarios consist of 39 previous masks, three global masks, 65
binding cuts, 78 per-association effect cuts and 182 local withdrawals.
All filtered signatures are parsed. Withholding global ID cleanliness
removes 39 members, record cleanliness removes 78, and both remove 117.
The remaining 65 collection readers use only the proxy return contract.
All three global variants pass RBS validation.

    ee659335ac51a1d16420e746a285b27a4327fa84a47c9e09c643e4856597d3fb  many_tests.json
    6aaaa1f00174a7ebcbf57e1ca0c5d2c710fe8fe86fd6e38702cbc1ef5393a598  many_lost.json
    06d81fd06fbbb45535c41ed5910bb07f2a2e1680b9b1d923418d161e98815bd4  many_rollback41.rbs
