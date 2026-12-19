# Direct has_one on the pinned model snapshot

From the repository root after many_graph.md, keep the same output directory.
Run each stage in order, including graph_deps to rebuild the imported modules.

    d=verification/derive/peer6/m7
    o=tmp/r91/cert.I76NX9Dw
    for stage in graph_deps one_direct one_deps; do bash "$d/$stage.sh" "$o" || break; done

singular.rbs extends graph.rbs by 77 conditional members on 11 direct
declarations (1,119 including two auxiliary members). No authored slot
credit. This projection retains the conditional collection writers.
The four exclusions in scope_filtered.rbs are a separate experiment.

OneDirect.allReturns handles finite sequences at one fixed association.
Use ordinary generated dispatch, a well-typed old cache and database,
nullable target arguments for assignment and zero arguments for the
other operations. Constructors use their no-block form. Cache effects
between calls must preserve the nullable target invariant. Unlike the
belongs_to model, reset returns nil. A cache miss can fetch a fresh value.
ReadBack.combined connects each such result to its reparsed signature
in the 77-member suffix, given equality of the decoded entries checked
by the driver. No claim of totality, identity, or preservation of writes.

The isolated SQLite reconstruction exercises seven calls plus two nil
assignments per declaration. With an existing StoryText, clearing
Story#story_text= tries to null a shared primary key and raises a datatype
mismatch. Assignment on an empty relation succeeds. This is a synthetic
probe, with no production callbacks, validations or live app boot.

Revoke the affected declarations on source/schema drift, changed
dispatch or incompatible cache writes. The ledger tests 672 cuts,
including Message's discriminator and the global singleCache assumption.
Column keys refer to route witnesses only. Invalidate and rebuild the
entire projection on schema drift. The extraction, reflection reconstruction,
library rules, JSON transport, parser and real execution correspondence
are external assumptions. No product or rename authorization follows.
