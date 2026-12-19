# Exact withdrawal for the research projection

From repository root, with the same tools as reader_owner.md and a fresh relative output path:

    d=verification/derive/peer6/m7
    o=tmp/r91/bypass14
    bash "$d/extended_replay.sh" "$o" tmp/r48/parslet-2.0.0.gem
    bash "$d/extended_cuts.sh" "$o"

SHA256 for extended_members.json and extended_effects.json respectively:

    4366d527c989cf12eac8ec800341c78100b0fb9121a6bde791e67525bc2fb409
    7c427ad878c0454b5f02dd908459bc5e68815a5b098a8ece1ffb0fbac0be6ed8

For 23 Search declarations and nine state nodes, Ruby computes reverse distances
from revoked nodes. Lean checks all 76 edges against the supplied graph, all
35 scenarios (baseline, every singleton, two joint cuts), and rejects each of
1120 individual live-bit inversions. Each reduced file is parsed and validated.
Of 68 declarations, 61 survive page replacement, 59 survive additional loss
of @q, 63 survive loss of @results_count alone, 51 survive loss of initialize.
The 45 unrelated declarations require independent evidence as before.

ExtendedCuts.iffRetained proves both directions for any original Search member
with a known key, under binding, totality, respect and acceptance. Paths include
length zero. This is exact for the supplied dependency relation only. Extraction,
graph completeness, RBS decoding, actual dispatch and the base contracts remain
assumptions. Hidden effects or cross-class mutations require broader revocation.
These are projection counts only, with no change to the historical denominator.
