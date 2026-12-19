# Conditional application typing for permit

This is a research checker. It never installs RBS. The frozen text is
1523's PermitPaths::SOURCE (comment 2b261191). Run from the repository root.

```sh
bundle exec ruby verification/permit/examples.rb verification/permit/permit_paths.txt
bundle exec ruby verification/permit/check.rb demand.json rows.json candidate.rbs
```

The first command checks synthetic decisions and the omission theorem.
The second checks a proposed declaration. Neither command establishes
the truth of a supplied fact. The second command expects three separate
inputs. A trusted demand names a zero-argument application caller and
an exhaustive nonempty array of paths. Each path has a unique site
(binding source digest, root, entry and branch) and a write kind
(literal, external or callback). The proposed array contains owner,
caller, site, write and facts on each row. See examples.rb for the wire
shape. Only the string proved satisfies an obligation. Duplicate sites
and extra fields are rejected. The last input is the complete canonical
class declaration, including the trailing newline.

## Boundary

Permit.sound composes four explicit hypotheses. Facts attests each
path-specific assertion. Covered connects every actual normal return
to the same result of a send on a demanded path. Installation justifies
a standard receiver for a literal installation under the entry, setter,
initialization, helper and stability conditions. RailsPermit is the
public API premise about a normal result under ordinary dispatch,
Symbol positional arguments only, no block or refinements, a standard
factory and fresh allocation. Neither termination nor the type of any
key, require result or globally callable clean follows. RBS decoding,
the Ruby source binding and the completeness of the path inventory are
outside the Lean proof. Omission.lean proves why the last condition
cannot be dropped even if every submitted fact is true.

## Replacing synthetic evidence

1. Rebuild demand independently from locked source and root inventory.
   Include transitive subclasses and both branches of any unknown write.
   Reject missing root inventory, stale digests and unsupported call syntax.
2. Join 1523 and the dispatch reader by exact source, root, entry and
   branch. Verify application definition identity, setter alias, active
   contract and method provenance. A matching snapshot of the four
   methods plus setter and initialize does not establish per-instance
   dispatch, lexical refinement absence or stability.
3. Reject unresolved obligations, untyped branches, displaced definitions
   or conflicting observations before projecting to the strict input.
   Never translate observed output to proved. A missing path remains in
   demand even when it has no proposed witness. Keep synthetic positives
   isolated. Supply no production declaration until all four hypotheses
   are independently justified.

## Negative controls

Run `bundle exec ruby verification/permit/controls.rb`. The fixed JSON is
1524 comment cb676250, with a final newline. An optional second JSON
input is compared with this fixed demand. This is a lower bound specific
to the fixture. The numeric key is the position of the exact tuple of
source digest, root, entry and branch. The Ruby indexing and the reference
inventory are trusted. Controls.necessary proves a necessary condition
for promotion. Passing this screen alone cannot produce Permit.Facts.
The script has no positive path. It checks all twelve individual
deletions and all twelve isolated refusals even with the global gates
artificially open. The observed return value never enters the checker.
Visibility.lean explains why a snapshot shared by two executions with
different results cannot justify acceptance of the successful execution.

State.lean derives Installation from a trace for each eligible send.
A verified standard installation establishes the invariant. An unknown
write invalidates it, and only another established installation can
restore it. The scan is exact for the Boolean abstract machine. Labeling
a step preserve requires independent evidence about aliases, callbacks
and interference. A matching lookup is insufficient. This proof does
not discharge the trace extraction or alter the callback rejection.
