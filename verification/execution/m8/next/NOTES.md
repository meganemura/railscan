# Incremental review

Run bash next/check.sh from the audit directory. Use a disposable unpacking.
The root scripts are the previous snapshot. Running the previous run.sh
rewrites the baseline ledger. The incremental suite regenerates the new one
from next/a91293ad.tsv and the changed files in next/current.
next/HEAD pins the code under audit. The individual review directories
are separate patch overlays, not the integrated product. Probe scripts use
the real plain-gem CLI on synthetic source and require that the two
counterexamples reproduce. They should fail once fixed.
The peer table records reported observations, not additional local tests.
Only the two selectors withdrawn in the immediate-send change lose their
old evidence. Other rows keep the older observations unless explicitly
rechecked. The two new model lemmas about dispatch and two about tap do not
prove extraction correctness. Revoke the first transfer if the host or
selector can change. Revoke a container invariant on a possible alias write
unless the written value also satisfies the invariant.
