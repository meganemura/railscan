Run after lobster_tail.md, guard_exit.md, job_exit.md and vote_dispatch.md.

    d=verification/derive/peer6/m7
    ruby $d/slot_partition.rb tmp/r74/fix/actual.json tmp/r91/{init_tail/tails.json,vguard1/proof.json,jobclean1/trial0.rbs,votesite3/candidate.rbs,slots.json}

Expected SHA256 13ef81f0ddc8010a7b66319de5bd779486c7eed6ffe875398bc39a753a699df9.
The 1131 conditional slots cover 757 complete, 10 partial and 2 missing
definitions. Separately, 7 private initializers have direct invocation
results behind void and one protected validation has no declaration.
Their inclusion in a model-only inventory gives 765/3/1. Three universal
rest inputs would give 768/0/1 for contract availability only. None
increase concrete coverage. Slot 977 remains withdrawn and 948 is widened.
The checker proves partition accounting and checks exact ordered labels.
Four relabelings fail. Source identity, decoding and the slot evidence
remain external. The legacy ledger is not a proof of product output.
