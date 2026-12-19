# Recover interface copies without counting authored methods twice

Follow status_bindings.md through envelope1. From the repository root:

    d=verification/derive/peer6/m7
    bash "$d/record_replay.sh" tmp/r91/{wbfacts.json,envelope1,records2}

Fresh replay on the reconstructed snapshot (lock mismatch as in external_names.md):
joined.json d15a07a833b254de303b1c95e3cb6d9b0156201f5f9cd55dbfae99c5bd3d3069
domain.json 0605313e40a23482af736a4ec592b87ef1314b2060a060936b0446f8041ca93c

Across 849 files a line reader checks declaration order and host lists
against the parser inventory and permits just two method edits. DefinitionBuilder
rechecks all 552 direct methods on 12 _Record and _Shared interfaces.
497 lack a matching authored selector, 14 lack a complete public path.
14 primary declarations and 25 existing copies agree. Two further copies
match after projection. Leafable title now returns ::String? for zero
arguments only (rest and keyword rest bot), and Oauth::Client
refresh_metadata_document returns (self | ::Oauth::Client | nil).
Top-level non-Any non-Void returns 465 to 467 of 564 overloads.
This syntactic measure permits nested unknowns. No new authored slots
(903/943 conditional), product confirmations or rename permissions.

Transfer requires a valid contract on the same receiver and inputs
including its normal exit state. The lookup chain, complete receivers,
translation to branch strings and their interpretation remain premises.
A changed premise suspends the dependent declaration including inputs.
Of 613 single-source cuts, 44 affect 46 host links across 41 declarations.
Reject 27 same-name same-type substitutions and dropping the first host
in each of two multi-host rows. Rebuild all files on invalidation.
These finite checks do not prove extraction or concrete Ruby dispatch.
