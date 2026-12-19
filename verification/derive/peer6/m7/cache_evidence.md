# Cache evidence linked to emitted union

After writer_replay.sh, run bash "$d/cache_evidence.sh" "$o".
SearchExit.emit supplies the original type arms from the accepted fact set.
Seven surviving Search#results rows retain Relation and Array[Topic].
The checker rejects eight invalid fact sets, fourteen one-arm substitutions
and twenty-eight insertions after withdrawal. These controls exercise the
projection and do not count as new application slots.

CacheEvidence.projected replaces the two value-bound premises of
CacheCut.survives with evidence obligations. Every reachable occupied
cache must have a SearchExit.Trace when the field is live. Every normal
miss with live perform! must have a corresponding worker exit. The proof
uses the trace origin lemma and the Rails contracts to derive membership
in the same emitted alternatives used by the retained row.

The model uses none for a nil cache. All represented stored results are
truthy. Unknown values, including false, require separate modeling or
withdrawal. Complete traces and worker coverage, Rails API and dispatch
assumptions, faithful decoding, dependency completeness and mapping Ruby
values to the modeled domain have not been established by the checker.

## Repeated reads

CacheSequence.sequence discharges both evidence obligations inside the
finite event model. Starting with Trace.fresh, arbitrary interleavings of
valid external events and cache calls yield only values in the retained
union and leave a trace for the next call. A miss includes the completed
worker exit and final store as a single transition. Intermediate effects or
exceptions visible to reentrant observers require separate evidence.

## Reentrant misses

CacheNested permits nested operations after an empty read and before
an outer write. Complete distinguishes successful return from an exception.
The inner store remains visible if the outer computation raises. A normal
outer completion overwrites even a truthy inner store. The MRI fixture
observes an additional hit before each completion.

The simulation preserves the list of normal return values in completion
order and the final cell. It inserts a ghost clear immediately before the
outer store to reuse the earlier fill rule. No observer is admitted at
that point. This is a simulation for those observables only. It cannot
justify a claim about actual clear events, external effect order, exception
types, concurrent races or alias mutations. Each worker must still have
valid exit evidence in the state where it completes. The model does not
prove that arbitrary callbacks preserve that evidence.

After a modeled exception, afterException proves membership of every
completed inner return, the next successful result, and equality of the
last stored value with that result. If an unknown callback broke history,
resumedCriterion characterizes the next outer result alone. Every occupied
value still possible at resumption must belong to the emitted union. An
empty cell needs only the normal worker contract. Array[Story] fails this
test immediately. This weaker observation does not validate past results,
inner calls, or the safety of an unknown worker. Forgetting history never
creates evidence for the value currently in the cell.

## Decision after loss of history

CacheGate.criterion decides the next-result property over a supplied,
nonempty set of possible cells. Unknown evidence and an empty inventory
are withheld. An empty cache is a separate modeled value. approved also
requires the exact fact-derived declaration to survive upstream checks.
The gate never reinstates a revoked signature. Completeness of the supplied
set is essential and is not inferred from samples.

All 8192 subsets of the 13 modeled cells are compared with an independent
exclusion test. Of these, 2047 nonempty sets omit both incompatible arrays.
Across 35 projections, seven allow the original row, giving 14329 accepted
pairs. These are synthetic decisions, not additional app slots. The gate
requires no previous trace for this single observation but does require
all normal worker exits to remain covered.
