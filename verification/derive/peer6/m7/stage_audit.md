# Aggregate check of the reported Lobsters composite

    lean verification/derive/peer6/m7/StageAudit.lean

The integration report on 2026-12-18 UTC compares fd208876 and
1f0c526b with 1,353 slots. The latter pins Scarp 0.3.2. Reconstruct
the old intermediate counts from the stated stage increments.

| Stage | Old | New | Increment before | Increment after |
| --- | ---: | ---: | ---: | ---: |
| s5 | 451 | 417 | | |
| s1 | 473 | 436 | 22 | 19 |
| s2 | 475 | 438 | 2 | 2 |
| s3 | 509 | 472 | 34 | 34 |
| s4 | 539 | 504 | 30 | 32 |

The reported checker totals were 206 to 203 and 11854 to 11851.
No local official measurement was made. The reported difference
covers 54 rows. Under aligned, distinct keys with one entry per slot,
35 net losses imply at most nine gains. If exactly 38 lost coverage
there are three gains and 13 other changes. These last figures are
conditional arithmetic only. The original report said approximately
38. File offsets, duplicate keys or omitted rows could invalidate
this decomposition. The actual row inventory and causal attribution
are outstanding. Equal net gains at s3 do not prove slot preservation,
as the Lean witness demonstrates. Do not compare the 1,143-slot
research projection directly with this denominator.

## Integrator follow-up

On 1f0c526b removing #40 yielded 541 (+37 from 504) and removing
#36 yielded 505 (+1). Removing #32, #29, #37 or #38 individually left
504. The arithmetic residual against 539 is +3. These individual
interventions do not establish disjoint sets of affected slots or
additivity. Merge #36 also involved a local workspace adjustment.
No per-slot classification is assumed. The later main 48cb9fbf is
a separate version.
