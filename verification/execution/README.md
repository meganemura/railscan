# Conditional reader evaluation

Run `bash verification/execution/check.sh` from the checkout with Ruby 3.4,
Prism 2.1 and Lean 4.36 on PATH. Pass an absolute path to example.rb to see
the candidate JSON and observations. Use trusted fixtures. The driver evaluates
accepted text in a fresh module in its own Ruby process and provides no sandbox.
The generated assignment conditions intentionally exercise Ruby's warning.

The class wrapper in example.rb is fixed, including LF and spaces.
Replace the method expression using this grammar, retaining every parenthesis.

    e ::= record | x | true | false | nil | raise()
        | (@record = e) | (e && e) | (e || e) | (e ? e : e) | (e&.nil?)

Prism proposes Code. Lean independently renders the entire class and compares
the input bytes before lowering. A malformed request or mismatch yields JSON
null, distinct from a Ruby nil. No claims about the return value are sent
to Lean. The driver compares the returned pairs with MRI for an absent field,
nil, false, true, zero and an empty string in order. id0 denotes zero, id1 the
same string and id2 the argument object. A pair records result or RuntimeError
and final field including absence. Equal observations cannot detect every
extra read or repeated write. There is no trace completeness claim.

Import Bridge for ReaderBridge.checked, correspondence, known, proceed,
chosen and writeThenRaise. RubyEval.run returns an outcome and heap.
RubyEval.Allows excludes unknown. shortCircuit preserves the left result and
its heap on a stop. aliasRead requires identical receiver identities.
SourceExits.Runs connects through RubyEval.reuse for two atomic operands.
The older RubyEval.readerSound concerns a different fixed class and signature.
It gives no RBS guarantee for Box.

Assume ordinary attr_reader, Kernel#raise outside any rescue, standard nil?,
no redefinition, instrumentation or concurrent writes. Only self's @record
changes. Objects are opaque identities. The concrete test domain does not
bound the Lean heap. Byte equality proves membership in this printed grammar.
The correspondence to Ruby parsing and dispatch, input acquisition, JSON,
Lean execution backend and observation harness remain outside that proof.

A single Lean process reads JSON lines to amortize startup. A persistent
service would need request correlation and recovery. Compiling the same
definitions could reduce latency but still requires trusting execution.
A consumer can instead import the pure definitions and check concrete
equations in the kernel. A certificate of observations alone would leave
source binding unchecked.

## Writer calls

The second accepted class inserts this method immediately before run.

    def record=(v)
      @record = v
      false
    end

The last expression can instead be `raise()`. Use either `self.record = e`
or `public_send(:record=, e)` for the entire run body. The JSON site carries
the zero-based byte offset of record or public_send, the call form and the
writer exit. Writer.checkSite checks the full source and the offset. This
position describes the outer send only. It does not establish dynamic lookup.

Assume standard public_send, the exact public writer above and unchanged
dispatch during evaluation. The RHS runs once before entry. With argument x,
the direct form returns x and the explicit send returns false, both storing x.
If the writer raises, the store remains. If the RHS raises, only its own
effects remain. Writer.result and Writer.rhsRaised quantify over initial
environments and heaps. No other method body or receiver is supported here.

## Whole method bodies

Run `bash verification/execution/body.sh APP OUTPUT` with models, controllers,
jobs and helpers under APP/app. The application is read as text only.
before/stats.json counts unsupported node occurrences in the old expression
fragment, ignoring the class wrapper. current/stats.json counts the first
blocker per rejected definition and current/rows.json holds the source digest,
zero-based byte range, owner candidate, IR and oracle keys. A second Prism
pass checks for drift. Audit decodes the entire IR and checks expression shapes
including the skipped arms. This measures translation, not reachability.
Parameters, defaults, receiver and lexical environment are inputs at entry.

Body extends the expression experiment with a separate state for locals and
the current receiver's fields. Other identities and external effects are the
responsibility of the supplied World. Strings and aggregates are immutable
snapshots. Object identity, alias mutation and reflection on those snapshots
require separate evidence. A sequence evaluates left to right. The explicit
exit carries a value through nested handlers. A missing call, unclassified
exception or exhausted fuel has no accepted outcome. No dispatch is inferred
from a method name. Probe's small synthetic World is only for compare.rb.

Each consumer must record these assumptions and withdraw the indicated
evidence on change.

* B-SRC binds the file digest, definition range, parser and lowering version.
  Discard affected rows on any change and rerun both passes.
* B-ENV supplies the actual method entry values, initialized locals and receiver
  fields. Reject a binding when defaults or argument mapping change.
* B-SEND supplies stable lookup, constants, effects and argument binding per
  site. Delete the oracle entry on ambiguity or invalidation. Withhold the
  containing proof if the domain includes unmodeled aliases or encoding effects.
* B-CORE assumes ordinary literal semantics, string conversion, assignment and
  raise with a string. Withdraw affected expressions if those primitives change.
* B-BLOCK permits only standard Array each and a single synchronous transaction
  yield without a transaction argument. Revoke permits on altered dispatch or
  control behavior. Rollback classification is explicit and only affects the
  return value. In-memory writes survive. Database effects are outside Body.
* B-EXC supplies exception matching for bare rescue. Return none on withdrawal.

Source extraction, completeness of oracle domains, generated signatures and
conformance of the machine interpreter to the kernel are outside the theorems.
The old ReaderBridge import and its byte-level checks remain unchanged.

## Persistence boundary

Run `bash verification/execution/record.sh` with the fixture bundle installed.
For a replay add absolute arguments APP OBSERVATIONS SHA256. The JSON list
has owner, column, not_null, default and new, plus assigned for an observation
after assigning nil. The reader must have the exact single self-call IR.
RecordProbe uses the same Body.run as the application projection. It checks
the fresh and assigned cases only against recorded observations. The other
states are checked on synthetic SQLite tables by record_test.rb.

RecordHeap tracks one projected text column per identity in two stores.
The database rejects null writes to constrained columns. A successful write
or fresh load synchronizes the receiver. A later assignment can invalidate
the reader conclusion while leaving persisted? true. A failed write leaves
the already modified receiver dirty. Applications must supply all of:

* R-SCHEMA fixes the default, type and constraint for the column. Remove
  the schema binding on migration or a change of adapter or serializer.
* R-LOAD requires a complete projection, a valid database snapshot and a
  successful find or committed create! with this value, after callbacks.
  Withdraw on partial select, rollback, reload or a callback that changes it.
* R-CLEAN requires the same receiver and no later dirty write including via
  an alias. Invalidate Synced at a write or an unknown effect.
* R-READ binds a unique standard reader site to that column. Delete this
  oracle edge on override or change of lookup. No reflection or dynamic
  reader generation is proved by the model.

The branch proofs use the projected save and find operations. No assertion
is made that arbitrary real callbacks implement those operations.

To check the optional connection to the separate signature proof, pass
the pinned Param.lean to param.sh. The script raises the elaboration budget
for the unchanged reduction proof. ParamConnection.contractFor supplies its
nullable response premise from the projected store. The connected theorem
requires the certificate shape and an allowed return. It does not establish
that Prism or the signature reader faithfully produced that certificate.

The collection extension also covers map, map with a symbol, select, filter,
reject and tap. Extend B-BLOCK only with a stable standard method, a single
element per yield, no concurrent structural mutation and no escaping block.
Symbol conversion also needs an attested target through B-SEND. Block locals
other than an explicit single parameter are rejected. For transaction, the
adapter must classify rollback explicitly and model exactly one yield.

## Stage handoff

Run stages.sh APP OUTPUT/current TABLE SHA256 DEST after body.sh. TABLE is a
JSON object keyed by stage name, each value an array with owner, singleton
(boolean), name, slot (return or parameter name), type, file and line.
Keep the original row and a source_sha field where available. A .rb location
under app/ must agree with the definition. A signature-file location alone
does not identify a body. The join requires a unique definition and slot.
S-STAGE pins the ordered input by SHA256. Recreate the join on any stage
change. B-SRC still requires that those definitions are the loaded ones.
The stage table is evidence supplied externally, not a verified RBS parser.

Each result includes the definition span, ordered parameters and candidate
IR. Keep lower, candidates and synthetic separate. The synthetic witness
uses empty stores, a receiver numbered zero, no sends or block permissions,
and fuel 128. It merely illustrates a model return. It does not demonstrate
entry admissibility or a universal type. Witness.normal_sound is the generic
link for a successful model check. An unresolved row may still be useful to
a proof supplied with a real world. Never use these counts as product gains.

Set CUT to comma-separated B-* IDs to withdraw dependent candidates. Rerun
with LEDGER, LEDGER_SHA, APP and EVENTS (a JSON array of invalidations) for
optional dispatch metadata. Dispatch.resolve requires a unique matching
file, digest, both positions, selector and target, and active dependencies.
An incomplete target remains conditional. Binding data is never substituted
for a method result. A missing event list is not an empty list.

stages.sh additionally generates kernel-checked existence statements for
each distinct IR with a successful synthetic probe. proofs/index.json maps
the IR SHA256 to definition ranges. Strings are encoded as lists of scalar
numbers. Do not track these generated files. This check uses definitional
reduction, no native proof shortcut. It proves the existence of a normal
value and final state in that particular empty environment. The association
between each Lean term, the JSON IR and the original source is external.

normalize_boot.rb TABLE SHA256 converts the source's eight pipe-delimited
columns to replay JSON. Use just the data rows with LF, including the final
newline. Pass the digest of the resulting JSON to record.sh. The table
reports classes, so this mode checks NilClass or String and persistence,
not specific returned strings. It also checks the method line. Separate
the unsaved domain from the persisted domain of any signature. A marker
of persistence alone still cannot rule out a dirty in-memory column.

## Saved-side reader policy

Saved.actualReader characterizes safety in the projected text domain. The
non-null interface can stay exposed exactly when the live, cast column is
not nil. Saved.greatest gives the largest safe subset of persisted records.
No nil writer is sufficient under a valid initial read and closed effects,
but stronger than needed. Demoting all dirty rows is also sufficient when
clean rows are synchronized. Withdraw P-SAVED per field for every alias on
a possibly null write or unknown effect. A later attested non-null assignment
can restore this field. Requiring a whole saved interface needs this condition
for every promised column at each observation, including callbacks.

Run nil_sites.rb APP SCHEMA SHA256 to list literal nil stores. It scans
all syntax including callbacks, checks file and schema identities, and lists
possible tables by column name. An explicit setter, indexed store, listed
write method or direct update hash gives a candidate. A query condition,
an initializer argument or an unrelated hash does not itself establish
a persisted write. Verify receiver ownership, writer implementation,
association keys, caller history and branch guards separately. Revoke
P-PATH on any change to source, schema, callbacks, alias or dispatch evidence.
The scan does not close arbitrary dataflow through variables, splats, custom
writers, implicit conversion, SQL or reflective calls.

Use table.rb DIRECTORY MANIFEST to convert pinned tab-separated exports.
MANIFEST is an ordered JSON object mapping each stage name to the SHA256
of its NAME.tsv. Redirect stdout to TABLE for stages.sh. Pass a fresh output
directory to avoid mixing runs. The stage exports are already generated
signatures. A row in these exports is not a type theorem.

The handoff includes candidates.tsv and lines.json. The latter indexes
the original TSV with its header on line 1. The lower set includes untyped
slots with a complete body. The candidate subset excludes ambiguous matches,
unsupported parameters, untyped components and unresolved nullable reviews.
The witness subset has an additional kernel replay in the synthetic entry
state. An argument slot on a method with such a witness is still just an
input obligation. A stage hash change invalidates all corresponding line
numbers. Pass CUT=S-STAGE to withdraw every stage binding.

lower.tsv includes every matched slot with a translated body and its hold
reasons. The stage summary excludes missing entries marked with a dash,
outer untyped and constructor void from the supplied typed denominator.
It counts nested untyped components there, but withholds them from the
proof queue. Hold reasons can overlap. B-OWNER requires matching lexical
and runtime owners. For an assignment to a constant from Data.define this
includes ordinary Data lookup and unchanged constant identity. Discard the
match if those conditions fail. No concern inclusion is inferred here.
