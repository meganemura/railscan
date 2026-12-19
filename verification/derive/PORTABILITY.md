# What transfers beyond the shop fixture

These are conditional research outputs. No source recognition below adds
a reviewed gem method. Keep output outside the project's signature path.

| Rule | Reusable input | What has to be established again |
|---|---|---|
| Receiver intersection | Boot model catalogue and required operations | Completeness of the receiver domain, association targets, visibility and writes |
| Alias-preserving field bounds | A field type for each constructor input | Every later write, including indexed and aliased writes, stays in the destination domain |
| Association sum | Query can be skipped, decoder accepts integer results | Whether a skipped query returns literal zero and whether a real empty query decodes zero |
| Adapter partition | Site, adapter identity and serialized registration | Ruby site extraction, complete active registrations and storage type |
| Controller exits | Normal API results, exception classes and structured control flow | Standard dispatch, literal arguments, inert condition reads and the supported exception model |
| Direct initializer result | Last assignment or explicit parent contract | Private body view only. Never use as the result of new |

The frozen RATES tariff, Tracking tokens, named helper conventions, integer
codec profiles, Data and Struct layouts, CurrentAttributes provider choice
and particular Cable executor are shop assumptions. The direct view also
uses two snapshot-specific super premises. No rule establishes that every
external call satisfies the selected input profile. For migration, supply
independent evidence for each profile or withhold the dependent proposals.
The shop denominator is not the denominator of another application.

## Four input records

Generate inputs.jsonl with 1523 replay_exports.sh at b38b43cc (pd comment
id prefix, on d9014c50). Use the clean boot and m from README.md.

    head -3 "$inputs" >tmp/integer-only.jsonl
    tac "$inputs" >tmp/reordered.jsonl
    INPUTS="$inputs" bash "$m/run.sh" "$s" tmp/four
    INPUTS=tmp/integer-only.jsonl bash "$m/run.sh" "$s" tmp/three
    INPUTS=tmp/reordered.jsonl bash "$m/run.sh" "$s" tmp/reordered
    cmp tmp/{four,three}/plan.json
    cmp tmp/{four,reordered}/plan.json
    BODY=1 INPUTS="$inputs" bash "$m/run.sh" "$s" tmp/direct
    bash "$m/run.sh" "$s" tmp/blank
    diff -qr tmp/{four,blank}/sig

Partition.lean computes membership for each adapter. It proves exact
membership and invariance under appending unrelated rows. Stable sorting,
JSON serialization, SHA-256, adapter extraction and comparison to the
booted model are Ruby responsibilities. The external String row is kept
separate and unused. Protocol derives its proposal locally. A missing
optional export and explicit revocation are distinct experiments.
The latter disables dependent plans, without trying alternate proofs.

## Controller subset

Use the cases.rb from 1526 c5e42f09 (pd comment). The input to actions.rb
is a Ruby file containing one direct ActionController::Base subclass.
The denominator covers all direct def nodes inside it. No template, test,
implicit inherited method or real application is counted here.

    ruby "$m/actions_test.rb" "$fixture/cases.rb"
    ruby "$fixture/cases.rb" tmp/probe.rb
    ruby "$m/actions.rb" tmp/probe.rb tmp/exits
    ruby "$m/actions.rb" tmp/probe.rb tmp/no-render render

API assumptions follow 1527 a2f0a2fd. Normal plain nonstreaming render
returns String, head returns true, redirect_to returns Integer. Both
redirect_back forms require redirect_to. API exceptions split into
ArgumentError and other. Only ArgumentError rescue is modeled. Bare
return is nil. Branches range over both flag outcomes. Both nil and false are falsey
in this restricted value vocabulary. Test both arms of the
short-circuit rules. An unknown outcome prohibits emission when reachable.
An uncaught exception alone contributes no normal return type.

Exits.emitted proves that every modeled normal return belongs to the
emitted list. Eval and run share the primitive control decisions and API
table. The theorem does not prove Prism lowering, truthiness in general
Ruby, the table, or RBS consumption. In particular, the 1526 negative
control for head :ok or return nil has model result true but an extra
checker diagnostic on the right operand. Keep it out of deployment.
15 fixture results are not additions to the 136 shop slots.

Helper calls are restricted to implicit receiver calls with no arguments,
one same-class definition and no override of the modeled API names.
The SHA and definition offset identify a helper premise. The caller
records transitively expanded keys. Removing a key with actions.rb
disables that invocation. A local return resumes the caller as a value,
while a raised exception can still reach its rescue. Cycles are held
pending a separate fixed-point model. The last actions_test.rb probe
checks an early nil return, nested calls, rescue and a recursive pair.

## Synchronous response selection

    lean "$m/Exits.lean"
    ruby "$m/formats_test.rb" tmp/formats
    root=$PWD
    (cd "$s" && bundle exec ruby "$m/format_conformance.rb" "$root/tmp/formats")

The model covers a synchronous collector with a single local parameter
and unique html/json/xml/js arms. It preserves a selected block return
across the selection boundary. The implicit caller continues after an
ordinary arm value. Negotiation may fail. The attribute subset is a
direct write to self, and normal completion preserves the right operand.
Literal early returns guarded by instance variables run before selection. Other registration effects and repeated formats are held. The request
domain is open by default. SCALAR_PARAMS=1 requires independent evidence
that each referenced key is absent or a String in all requests. A link
example cannot establish that premise. The fixture tests are independent
of the shop slot population. Rails examples are checks of selected
executions, not proofs of the assumptions.

## Class reader projection

Use the same unannotated inputs as the call audit in README.md. The
inputs file is the four-row registration export. Use a fresh directory.

    lean "$m/Factory.lean"
    root=$PWD
    ruby "$m/id_probe.rb" "$s" tmp/project/sig tmp/fields/fields.json "$inputs" tmp/factory
    for mode in scarp steep; do
      (cd "$MAIN" && SIGFACTORY_CHECKER="$mode" bundle exec ruby -Ilib "$PEER/flow_audit.rb" "$s" "$root/tmp/$mode-factory.json" "$root/tmp/project/sig" "$root/tmp/factory/exact" "$root/tmp/factory/protocol")
    done
    ruby "$m/factory_check.rb" tmp/{scarp,steep}-factory.json

The exact arm is a negative control that forwards a singleton signature
into a reader. The protocol arm requires a class with the inferred []
operation. Each class in the supported family must construct instances
of itself within the base bound. Membership does not imply identity.
The original constructor signature remains untouched. This experiment
uses only the existing shop family and does not widen its input domain.
Recompute after any registration, reader, writer, constructor or source
change. No lookup preservation evidence is generated. The Lean model
separates this additional obligation from the protocol. The Ruby extraction,
RBS interface generation, and evidence completeness remain assumptions.

## Rebinding and registered columns

Use the shop, boot facts, ea8278c2 MAIN archive and factory/protocol output
from the previous section. Set PEER to the directory containing 1522's
downstream.rb (git blob f9764651), rails_flow.rb (d33c2efc), flow_audit.rb
(0c40ba38). See 1522 comments 192a692e, ddaa02f5 and 76c0ca5f. The
attributes file is from 1523's replay_exports.sh used above.

    bash "$m/transport.sh" "$s" tmp/factory/protocol "$attributes" "$PEER" "$MAIN" tmp/transport

These are conditional overlays only. The upstream six stored reader
results require successful decoding of unmodified, persisted values.
The separate unsaved interface admits nil even for a nonnull database
column. For example Order.new.total defaults to Money but explicit nil
can replace that default. The union does not distinguish the two calls.
It does not cover failed saves exposed through a persisted-only interface,
or subsequent mutation. The four extra negative-control expressions are
not counted toward the regular call population.

A direct unconditional fallback assignment may lose an entry refinement.
The incoming model has a non-null parent. The parent's optional associated
row and the original receiver must both support the final projection.
The outgoing row retains only the model type. Rebind.lean checks the
back edge and premise availability. Its semantic theorem assumes Ruby
extraction and the model and projection contracts. The executable does
not establish those assumptions. The route-set projection is restricted
to the booted application and ordinary default helper calls. Both
experiments keep the original relation and collection proxy declarations.
Rebuild from the clean inputs if any boot fact, source, declaration, or
upstream assumption changes. Do not reuse stale intermediate results.

## Receiver requirements for mixins

After transport.sh, use its routes/sig as source. Keep NOTED unset.

    lean "$m/Host.lean"
    d=$PWD/tmp/transport
    ruby "$m/host.rb" "$s" "$d/routes/sig" "$d/modules"
    ruby "$m/host.rb" "$s" "$d/routes/sig" "$d/disabled" Array ActiveModel::Errors
    diff -qr "$d/routes/sig" "$d/disabled/sig"
    for mode in scarp steep; do
      (cd "$MAIN" && SIGFACTORY_CHECKER="$mode" bundle exec ruby -Ilib "$PEER/flow_audit.rb" "$s" "$d/$mode-modules.json" "$d/routes/sig" "$d/modules/sig")
    done
    ruby "$m/host_check.rb" "$d"

The research overlay derives module self requirements from three
operation contracts and matching registration sites. Singleton prepend
is represented by extend in this fixture. Host.lean proves the
intersection rule conditional on the complete receiver population
and operation contracts. The Ruby recognizer does not certify this
population, method lookup or implementation identity. Do not apply a
result to a second host without checking it. The verifier does not
justify a rename. Adding a scalar cast overload to the String parent
did not recover the super result and is excluded.
