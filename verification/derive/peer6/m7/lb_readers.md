# Conditional macro readers on the Lobsters snapshot

Use the same Lobsters checkout as rest_frame.md, ledger and
candidate.rbs from tmp/r74/fix, and Writebook as in reader_phase.md.

    bash verification/derive/peer6/m7/lb_readers.sh tmp/r91/bypass3

Expected hashes

    0cc693ec87d17e3b8c88e3d4d87ac9f5b93378439829e469a56857c2275e282e  fields.json
    3077db745d563595f073f58ffc5b4891f6e68f63b0068d598045db6f1d12343f  slots.json
    4ef6ee80a847e0f52667e609637526293d4da9be1c7626d0a6880ce4ab0ebe64  normal.rbs
    880cfea7f1b0e309c0453e9509838c4493683ed59990bdcfc050c367ba78be6f  allocate.rbs

136 app Ruby files yield 33 literal instance macro readers. The 112
Writebook files give 14 plus three define_method calls. Neither scan
found direct allocate or fail sends in this scope. This does not rule
out external entry, generated methods or bypass by reflection.

Derive ten of 33 Lobsters readers (30.30%) absent from the pinned
comparison RBS. Keep the original 769 definitions and 1143 slots,
including withdrawn 977, unchanged. These projections are separate.
Leave Search q and parse_tree and 21 public accessor inputs open.
Read back all ten and compare to an independent expectation. Retain
nil on failed Message writer, optional interval and searcher, and the
initial invalid reason. The ordinary profile assumes completed
construction before export and ordinary dispatch. Two stress profiles
force either observable allocation or an unwritten returning failure
path for every receiver, widening six types. Neither is an observed
application change.

LbReaders.sound is inclusion for a last-write model with an absence
alternative. All possible stores must be listed with valid payload
summaries. Assume direct initialization dominates normal export where
marked, complete instance writes, stable ordinary readers, correct
parameter contracts, default duration, interval result, standard to_i
and to_sym conversions and payload preservation. The parser adapter is
snapshot specific. Unknown writers invalidate the affected summaries.
The ledger is a conditional premise. Remove each referenced slot to
test withdrawal. No evidence for output adoption or safe renaming.

Separately, 28 generated fixtures exercise direct allocate factories,
guarded and unconditional initialization, ordinary fail, overrides,
string/symbol define_method and reader macros. Prism classifies the
fixed forms and Ruby runs them in anonymous modules. Compare the
observations in Lean. Nine admit non-nil. BypassInputs.covers relates
the predicted nil event to the three-path model. This does not infer
a closed class hierarchy or full source coverage from the scan.

### Conditional accessor experiment

After the first pass the script separately scans the pinned 136 source
files for klass=, generation_attempts=, id= and previewing=, including
operator writes. Seven concrete sites. Assume those sites cover writes
to the six corresponding cells. This excludes other callers, generated
mass assignment, reflective writes, extensions, and unobserved aliases.
Assume ordinary public macros, correct receiver binding in both preview
actions, post-construction export of both ShortId classes, integer
increment and the pinned conditional inputs at 846, 850 and 853.

The closed alternative gives 16/33 (48.48%), adding two previewing
readers (true or nil), two singleton class unions, an integer counter
and a string id. Removing closure gives byte-identical 10/33. The
remaining 15 accessors and two Search inputs stay open. No setter
contract or general restriction on setter inputs is inferred.
The 1143 authored slots are a different denominator.

LbReaders.allReads checks all stored tags along a finite modeled history.
The external rule permits arbitrary tags for open setters. The tag
model does not prove write extraction or binding. A later external
assignment of an Object breaks the closed inference, even for a
previously initialized integer counter. Keep both outputs for comparison.

    22f2e5da970c12ec29a1101b96533339c598ac84e50956c49c68534e6ef4ac00  closed.rbs
