# Fresh construction and the public reader

Set P to this inference directory. In the ff0b00fc checkout:

    bundle exec ruby -Itest "$P/option_phase_live.rb" scarp > /tmp/option-scarp
    bundle exec ruby -Itest "$P/option_phase_live.rb" steep > /tmp/option-steep
    ruby "$P/option_phase_compare.rb" /tmp/option-{scarp,steep}
    ruby "$P/option_phase_test.rb"

Fresh Shop copies with regenerated signatures. Only the two direct
constructor consumers get conditional results. A stable lookup supplies
the finite alternatives. Known literal data with no intervening mutation
specializes each to a singleton. The boot checks the reader line, owners,
two runtime results and nil on allocation. These observations are not
proof of immutability, complete dispatch or stability. The premise IDs
and source digest accompany each edge. Revoke on any change, including
alternate Hash#[] behavior or a second field writer.

The generated initializer has an existing Hash argument and void return.
Counting both as declarations, 2/8 to 4/8: returns 1 to 3 of 5,
argument 1/1, fields 0/2. One to three fully declared methods, no
partial, four to two missing. The public inputs of arbitrary callers are
not certified. Two generated reader returns remain open. No call gain:
11 typed and two no_method at every stage. Both checkers retain the
same two diagnostics on String | nil at to_sym, which rules out a clean
checker proof. No edits to the examined source. Parallel elapsed seconds
and peak KiB 34.228/160624 and 45.609/485168. The nonzero diagnostic
comparison verifies exact positions and messages against the baseline.

    ruby "$P/option_lookup_test.rb"
    ruby "$P/option_lookup_replay.rb" /tmp/option-{scarp,steep}

For each converter, retain both origins. One supplies the missing key
and takes the default. The other supplies a literal string and reaches
String#to_sym. Consult the installed core RBS in the latter case only.
The conditional dispatch ledger adds two sites if these are all callers
and the literal assumptions hold. Both are retracted for open callers.
The actual checker count remains 11/13 and both original diagnostics
remain observable. A context marked as a write is not the value of the
client reader at the same site.

## Combine fresh and cold reads

Set STORAGE=1 on the live command for the negative control. A uniform
nullable reader caused two new diagnostics on lines 7 and 10 in both
checkers. Reject that combination. With STORAGE=1 GENERIC=1 on both
live commands, compare the outputs:

    STORAGE=1 GENERIC=1 ruby "$P/option_phase_compare.rb" /tmp/generic-{scarp,steep}
    ruby "$P/option_storage_audit.rb" /tmp/generic-{scarp,steep}
    ruby "$P/option_storage_test.rb" /tmp/generic-{scarp,steep}

Both checkers now return :articles and :age at the consumers. Bounds
and defaults on the two class parameters include nil. A record overload
on bucket: "articles" refines just bucket, since a record may also have
a sort key. The initializer still takes the original Hash. These RBS
fragments require the closed, stable, exact-class scope and are not a
proposed public API for arbitrary inputs. In particular a Hash subclass,
later reinitialization, allocation with a forged parameter or a nonliteral
default handler can invalidate the results. Reopening restores the
previous literal stage with both public fields and readers unknown.

Counts on the original eight slots (no credit for constructor overloads):
2 to 4 to 8 conditional declarations. Returns 1/5 to 3/5 to 5/5 including
initialize: void; existing parameter 1/1 and fields 0/2 to 2/2. Complete
1 to 3 to 5, partial zero, unresolved 4 to 2 to 0. Both original
diagnostics remain. The checker reports the initialize body as untyped
at every step. This is declaration coverage, not complete body typing.
Calls still 11/13. Times 41.912/160168 and 58.366/475432 s/KiB.

## Local aliases

Run option_alias_live.rb like the live option command (no flags) and
pass the two logs to option_alias_compare.rb. The immediate constructor
is replaced by a copied alias followed by a local rebind, and a second
method selects between two allocations on a caller-controlled branch.
The nine-slot denominator includes the new argument. Leave it unknown:
Ruby truthiness does not imply bool. The two checker bodies are
:articles and (:age | :votes). Declarations 2 to 8 of 9, including
initialize void. Five returns, one of two parameters and two fields.
Complete/partial/missing 1/0/4 to 4/1/0. Calls 12/14 at all stages,
two existing conversion errors unchanged and byte-equivalent restored
JSON rows. Scarp 44.020 s/160464 KiB, Steep 58.865/388376.
option_alias_test.rb shows how reinitializing an object through an
alias invalidates a fresh-object result. Unknown effects and any
unresolved origin reject the projection. External construction remains
a separate premise for the generic class declaration.

## Generated reader inputs

Set CARD_INPUT=1 INGRESS=1 before running option_alias_live.rb and compare
the two log files with option_ingress_compare.rb. In the temporary Shop
copy, both Order methods resolve to the generated attribute module. For
a new object the boolean attribute is nil and its predicate false.
The private method has two ordinary callers. Read the generated contract
for each site after confirming the target, join bool and bool? and retain
nil from safe navigation. This uses the complete private-call inventory
as a premise. Removing a call target or opening ingress retracts the join.
The existing public priority example remains unknown at its argument.

Full denominator for the modified fixture: seven methods including
initialize and two readers, two fields, two inputs. Before 2/11 (void,
Hash), after the generic join 8/11, then 11/11 conditional. Complete,
partial, missing: 1/0/6 to 4/1/2 to 7/0/0. After adding the two new
methods, 19/21 calls typed. Both diagnostics on to_sym persist. A prior
version emitted an unparenthesized union causing a signature parse
failure. Reject such runs and parse before writing. Replay after the
fix restored the original report on withdrawal. Wall and KiB
36.598/160632 and 56.087/529588, concurrent. The boot runner separately
tests the private target with boolean probes. Such instrumentation is
not an additional inferred application caller.
