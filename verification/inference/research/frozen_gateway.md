## Frozen constructor records

This research replay models a public input by a fresh variable per
keyword. No caller census closes that input. Each slot is optional
while constructing the record. A required assignment makes that slot
required for the reader after normal construction. An optional nil
default with a truthiness guard leaves the slot optional. An absent
key raises on fetch. Its lack of a normal exit does not add nil.

Run ruby frozen_gateway_test.rb. To inventory source patterns run

    ruby frozen_inventory.rb PATH_TO_INTERFACE > /tmp/interfaces.jsonl
    ruby frozen_build.rb /tmp/interfaces.jsonl

For language_server-protocol 3.17.0.6 use lib/language_server/protocol/interface.
Of 326 files, 325 supplied records, one had no fetch. All 964 fetch
offsets matched getters, 591 inputs were optional. In an isolated core
environment RBS 4.3.0 built the instance and singleton definitions and
resolved each getter to its input variable. This is a source inventory.
It cannot predict how many concrete results will change in another
version, in the presence of other signatures, or under actual dispatch.

From the project under test (4718a8c0 with da76fb57 applied), set P to
this verification/inference directory. Use the project's Ruby 4 bundle.

    bundle exec ruby -Itest "$P/frozen_live.rb" scarp > /tmp/scarp.record
    bundle exec ruby -Itest "$P/frozen_live.rb" steep > /tmp/steep.record
    bundle exec ruby "$P/frozen_compare.rb" /tmp/{scarp,steep}.record

Repeat the three commands with OPTIONAL=1 HOP=1 and separately with
OPTIONAL=1 ABSENT=1. Input signatures come from init and rbs. Only the
synthetic client template is rewritten. This is not a general RBS editor.

A shadow environment temporarily invalidates bare Cell results. Without
invalidation the generic arity mismatch causes a diagnostic and exposes a
free Value1 at both callers. The fixed point recomputes these as
Cell[Integer, String] and Cell[String, Integer], then resolves the reads
to String and Integer. The final probe restores the original Cell class
and checks the projected client with both bare Cell results preserved.
Its diagnostics alone do not prove the results since the original
getter is untyped. Keep both intermediate checks and the path evidence.

Count two keywords, one ivar, initialize (void stays unresolved), two
fetch methods, the reader and all client results. Direct baseline 2/9,
shadow 8/9, projected 4/9. With intermediate calls baseline 4/11,
shadow 10/11, projected 6/11. The two observed baseline keyword unions
are checker output, not universal input contracts. Do not credit
generic relationships as concrete results. The negative fixture
omits the keyword or passes false. Both reads raise KeyError, so keep
both clients open even if a checker reports a boolean upper bound.

Require ordinary new, no escape during initialization, standard Hash,
binding and attr_reader, a single stable definition and dispatch including
the client, no replacement or reinitialization, and no conflicting
signatures. Recompute from fresh input on any source, boot, method lookup
or contract change. Stored byte offsets are relative to the individual
owner or client string. Cycles without a constructor witness stay open.
The source recognizer rejects extra definitions in its input file. A
production candidate still needs global checks for reopenings, signature
references, overrides and inherited uses. No rename evidence is emitted.
