# Source location audit

After search_bundle.md, run in a clean Ruby process from the repository root.

    d=verification/derive/peer6/m7
    o=tmp/r91/bypass13
    ruby "$d/reader_owner.rb" "$o"
    lean --run "$d/ReaderOwner.lean" "$o/owners.json"

owners.json 09ecbf826884944386fd125a729c9887a1293cbec189e772e74ae2e477dd6708

Load only five pinned Ruby files with ActiveSupport. No Rails boot or
application database. No application methods invoked. 20/57 public
methods match lexical owner, original name, arity, location and source
digest. All 12 Search entries are present, including its five previously
projected methods. The remaining 37 are unknown. The all-owner gate fails.
120 altered records and 12 omissions are rejected. ReaderOwner.depends
proves presence of corresponding observations given a true check. It
cannot establish truthful observation, freedom from later replacement,
or independence of method bodies from dynamic state. This is not evidence
for all loaded application classes or a safe rename.

## Reusable observer

    bash "$d/reader_owner.sh" "$o"

owner_plan.json bf2c97038b73f53d4c397049fd8a4d01ee10ab1098c15a36361fd60b9126dac9
owner_capture.rb 3be177b5bf2ffff182ae359e7c84b978977f4ba16ac824947ae3d3a59214922b
capture_controls.json 3de2a281f12837016e70b5e1bc4ca6a7f2440b281c5f6f1475902bc2785b5234

Only owner_capture.rb and the pinned plan are for potential use in an
already loaded process. Do not run owner_controls.rb in an application.
It deliberately prepends a shadow on an isolated class and installs
synthetic models. The observer indexes named modules already in ObjectSpace,
without asking the application to load models or materialize lazy methods.
An ambiguous name or a method not yet loaded is unknown. Generated-shape
means only public arity, original name, source file hash and generated
module identity. Same-owner replacements are still possible. Check in the
same process after facts and before reload. No use of result as authority
to emit or rename. No actual app boot was performed here.

    require_relative "owner_capture"
    puts JSON.generate(OwnerCapture.run(plan_path, Rails.root.to_s))

## Propagating a changed owner

    bash "$d/owner_filter.sh" "$o"

closure_inputs.json ce49c951777288a971874666a6b95c278346c1248c557783b7aa6ae9f9b71789
closure_outputs.json e8bce4086aff1c9d348ed07cec780fb6f0e17dd750e06e69bca2db66401c2c80
shadow_page.rbs cc9b6a0a62f02187bf6411904e6a03a6718f9723b3d9a505487cf0cd2e9f2fc9

The 23 nodes include the private initializer and 12 projected Search
members. Use local self calls plus explicit initialization and cache edges.
Only this graph is in scope. Dynamic dispatch, implicit callbacks, effects
outside this model and unrelated components remain assumptions. Start
from independently supported contracts, not circular evidence of types.
OwnerClosure.sound validates closure. Every rejected live node needs
a rejected dependency of strictly smaller rank. maximal then proves
no other closed subset of live nodes could keep more. The deliberately
cyclic controls check both a supported cycle and a revoked member.
ClosureFilter.exactRows checks re-read overload and owner/name membership
for baseline and all 23 single cuts. The observed page shadow is replayed
as one such cut. Five declarations are removed, including both workers,
perform! and results. Validate the 52 remaining conditional rows separately.
This is a relative change to the 57 proposals. It does not authorize
keeping the 37 unknown owners in any boot-verified set. Missing edges
can invalidate the interpretation of the result.

## State-sensitive filter

    bash "$d/owner_effects.sh" "$o"

effects_graph.json acc3c8236d9eb855117c2ad76eaf60cfd003b3f5bb970cca8ae2468c1bdea6b6

A synthetic singleton shadow returning the old page also writes 42 to
@q. Call-only withdrawal would retain the invalid q signature. Keep
57 rows without change, 52 with only a page cut, 51 with a page cut
and @q mutation, 45 with unknown changes to any Search field. An external
@results write alone keeps 56. These are conditional component counts,
not validated receiver counts. No change to the original 1143 denominator.
An independent Ripper traversal checks 17 read and 16 writer edges and
43 self calls/explicit premises in this snapshot, including both effects
of ||=. Reader initialization and cache-origin premises are shared rules.
The checker rejects one-edge deletions in each of 14 scenarios, and
outputSafe excludes every tainted dependency reachable from emitted
Search rows in that graph. Source completeness, mutation through aliased
objects, injected calls, arbitrary effects on other classes and external
writes remain assumptions. A replacement with unconstrained global effects
requires a wider withdrawal than this Search-only experiment.

## Combined research replay

    bash verification/derive/peer6/m7/extended_replay.sh tmp/r91/bypass14 tmp/r48/parslet-2.0.0.gem

Requires fresh output directory and the versions and sources in search_bundle.md.
Run only in an isolated research environment. See search_extras.md and
hash_fetch.md for the separate 68-member file and token diagnostics.
All owner and effect cut checks operate on the earlier 57-member file.
