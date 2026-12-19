## Return-rule audit

Pass the pinned lib/sigfactory directory to rules.rb, followed by two
APP SCHEMA pairs. The four SHA checks precede loading product Ruby.
Run bash record.sh for model checks and rules_test.rb (SQLite in memory).
The TSV lists return templates, not fully instantiated overloads. M denotes
a model, K a key, R a read type, W a write domain. Separate rows cover
subcases, so neither rows nor site counts are disjoint. Registry arms
can be replaced by a standing contract or withheld by query. A contract
row is a schema, not evidence that each installed gem satisfies it.

The selector column defines each count. These are **exposures**, not
failed premises. Names can collide and dynamic calls can be missed.
opt/nn read/write match a column name in any table with the corresponding
flag, without receiver resolution. nil_nn counts literal nil writes
including bulk attributes. 'other' excludes only an explicit optional:true.
find_array and group_aggregate count literal-array calls and immediate
group chains. 'def' is an upper inventory for unresolved contract matching.
A dash in check means no dedicated fixture. The named checks are assertions
on one variant, not exhaustive tests of every overload. Pattern rows use
the associated family as the exposure proxy.

### Model and withdrawals

Rules.characterization is a necessary and sufficient condition on a
projected computation over RecordHeap: normal nil requires a nullable arm,
and every present value must satisfy the non-nil predicate. Exceptions
contribute no normal return. For each template instantiate the predicate
with its declared non-nil arms (array includes element checks, true is
singleton, void ignores the result). This generic theorem does not prove
that a Rails operation implements its projection or that the TSV reflects
an installed RBS. Shape mismatches are model counterexamples to specific
instantiations. RecordHeap models text columns, not all adapter types.

* P-API: method, receiver, overload and projected output agree with the
  library contract. Withdraw on changed bodies, precedence, extension,
  ignored column or receiver type. Recheck each active contract.
* P-CAST and P-WRITE: decoded values and actual writer method returns
  respect their domains. Revoke on adapter, cast, alias or writer changes.
  Ruby assignment syntax returns the RHS even for a different method result.
* P-SAVED: the live projected value must be present (projected); a synchronized
  valid database is sufficient. Revoke on alias write, failed validation,
  transaction rollback or incomplete reload. Defaults are not invariants.
* P-HELD: visible live target at lookup, no stale cache. Revoke on FK change,
  deletion or scope change. Required validation alone never proves held.
* P-ENUM: decoder defined on the stored value. Revoke on out-of-map writes
  or mapping changes. P-UNGROUPED: exclude grouped aggregate receivers.
  P-SCAN: exclude loaded inverse proxy scans with missing keys.
* P-FWD: same target outcome, including nil handling. Revoke on method or
  owner change. P-INIT: all entries initialize and preserve the variable.
  Revoke on a missing path or conflicting write. P-GUARD: callback success
  dominates and remains effective. Revoke on skip, clear, or override.
* P-BODY: checker inputs cover actual terminal values. Revoke for incomplete
  overload sets, untyped-dependent selection or changed exit paths. The
  verdict probe shows how a supplied type passes through. It does not
  reproduce the upstream checker decision.

Keep distinct the following five return-shape conflicts:

1. Loaded inverse proxy find(ids) can contain nil. Require P-SCAN or widen
   the element type for that overload, not the array itself.
2. CollectionProxy replacement can return an Array instead of self.
   Specify the actual array result or prove the receiver-specific contract.
3. An association ids writer method can return records rather than keys.
   Split assignment syntax from the method contract.
4. An unknown enum can yield nil on a non-null column and in pluck.
   Require P-ENUM or allow nil in both domains when emitted non-null.
5. Numeric overload selection can give decimal for a duration. Require
   complete overload expansion and result agreement, including extensions.

Persistence is an additional known hole. Grouped aggregate Hash results
are a conditional hazard: Registry.group itself is untyped, so a typed
path to the grouped receiver must be shown before counting a violation.
Scoped/dangling targets, excluded columns and overrides challenge a
premise; they alone do not establish a bad emitted declaration.

### Recheck of proposed collection return types

The following rows replace the interpretation of the baseline templates
for the proposed patch only. The patch itself was not in this checkout.
The no-argument and callback checks use SQLite without an outer test transaction.

| Shape | Proposal | Result | Revoke when |
|---|---|---|---|
| replace(Array) | Array[M] | needs P-COMMIT | outer rollback may be swallowed |
| replace(Proxy) | Array[M] or Proxy | needs P-COMMIT | same |
| ids writer method | Array[M] | needs P-COMMIT | same |
| collection writer method | Array[M] or Proxy | needs P-COMMIT | same |
| delete, destroy | optional Array[M] | covers empty and aborted examples | element or method changes |
| <<, push, concat | optional self | covers failed validation examples | callback or method changes |

P-COMMIT excludes a swallowed rollback in the replace transaction.
The before-commit callback in proxy_test.rb invalidates it. Make the
entire result optional to cover that exit. The model theorem repaired
also requires sameProxy only on an arm that allows a proxy. It makes
no claim about contents of arrays or the association cache after rollback.
An exception at insertion and a normal nil at commit are distinct.

### Revised shop excerpt

Run ruby revised.rb EXCERPT on the supplied UTF-8 excerpt (one terminal
newline). It verifies the excerpt digest and parses 25 complete method arms.
Abbreviated multi-column pluck and paraphrased declarations are excluded.
These rows supersede the preliminary replacement proposal above.

| Revised arm | Model classification | Remaining premise |
|---|---|---|
| Inverse proxy find with an array | nullableElements and missingElement cover missing entries | P-SCAN now requires correct inverse metadata and all present records of the target type |
| Scalar and variadic find, relation and other proxy controls | P-API needed | dispatch and absence of missing normal elements for the selected arm |
| Enum reader and single-column pluck | enumNullable and nullableElements | P-ENUM now requires only that successful decoder images are declared labels |
| replace(Array), ids writer | repaired and optionalRecords | P-WRITE must exclude proxy results for these inputs |
| replace(Proxy), collection writer | repaired with both shapes admitted | P-WRITE includes target membership and allowed extension types |
| delete and destroy | optionalRecords | P-API for present arrays and their contents |
| append operators | optionalProxy | P-API for actual receiver identity |

The optional results cover canceled commits. P-COMMIT is no longer needed
to exclude nil for these arms. P-SAVED still applies to other non-null
columns. Withdraw these classifications on facts, overload, decoder or
method changes. Only the excerpt was available; neither the generator nor
the full type environment is verified by these checks.

### Checker overload choice under an untyped argument

| Rule | Candidate | Condition | Model | Finite control |
|---|---|---|---|---|
| Integer addition with a dynamic operand | first reachable result | P-OVERLOAD | OverloadAudit.exactChoice | overload_test.rb |

P-OVERLOAD requires the chosen arm and every actual result to be covered
by the same reachable set and every reachable return type to agree.
Withdraw on added overloads, missing ancestor definitions, expansion
failure, or changed call shape. Agreement on an empty set is insufficient.
The synthetic check deliberately produces two Steep diagnostics to observe
the type of the body. With the bigdecimal library, the first result is
decimal and all five reachable results disagree as a set.

Run ruby overload_trace.rb APP TABLE_DIRECTORY FILE:LINE ... with
the pinned stage exports. It reports immediate expression consumers,
the last expression, explicit returns, and every exported decimal type.
It cannot recover the full data flow of a checker from an exported table.
An internal resolution that is never emitted as a slot must not be counted
as an extra incorrect declaration.

### Independent expression witnesses

Run `bash translation.sh "$(dirname "$(gem which rack)")" [other source roots]`
with the pinned toolchain and Rack 3.2.9. Only literal synthetic fixtures
are executed. Root arguments are parsed as data. Counts are nested:
all definitions, bodies accepted by Lower, single-term witnesses, exact
matches. A mismatch is ineligible even on a dead branch.

Witness uses native MRI Ripper on a definition slice chosen by Prism.
It checks an ordinary def name and simple positional parameter grammar.
It computes selector byte spans and evaluation indices separately from
Lower. Its output and the Prism body are separate JSON fields.
CheckTranslation reads these pairs, one per line. It checks decoded trees,
not canonical JSON bytes. The source grammar supports nil, booleans, self,
local and field reads and writes, field logical assignments expanded to
short circuit and write, ternary branches, and zero-argument calls without
parentheses including safe navigation. Other forms can be rejected.

Translation.bridge is bidirectional for Body.Allows at fuel n+1 versus
observe at n. The extra step is the outer statement list. It preserves
the state after a raise. Unknown cannot witness Allows. No Body API change.
The fixture world is a test double for two selectors only.

* P-SLICE: trust file bytes, encoding, parser versions, enclosing scope,
  def selection, Ripper extraction and decoding. Rebuild both sides on
  any change and reject disagreement. A digest inside a label alone is
  insufficient for freshness. A reader can have no labels at all.
* P-BIND: require the actual receiver and argument/field layout, ordinary
  writable storage, no alias interference with the projected heap,
  and exact active dispatch with its effects. Revoke on frozen receivers,
  layout, method table, visibility, refinement or dependency changes.
* P-DEPS: track core/stdlib and magic/native specifications separately
  from lower-layer derived lemmas. Withdraw dependents transitively on
  changes or loss of any required lemma. Neither registry is supplied here.

The theorem does not verify parsing, effects of actual Ruby sends, or
generated signatures. Matching a body never promotes a signature.

### Two statements and interpolation

The JSON tools now consume complete bodies. Use Translation.fullBridge
at equal fuel on both sides. One statement is a group, two are a pair.
The earlier bridge still accepts a single term without its outer group.
Additional forms are a bare call with one parenthesized argument and
three-part interpolation with two embedded terms around an unescaped
ASCII separator. Ripper tokens supply call and string boundaries.
The token search rejects nested argument parentheses. The exact checker
still compares every subtree and send label.

The URL test loads the installed library. It checks three unmodified
results, then two controlled paths with ordered sends. P-STRING requires
successful implicit conversions to produce compatible strings. Withdraw
on conversion, encoding or dispatch changes. A non-string conversion
result triggers a runtime fallback outside the model. This test expects
unknown and keeps the case out of the matched denominator.

Translation.stable discharges the no-return obligation for every witnessed
prefix, including interpolation and calls under the existing World model.
Given full acceptance of a pair, Translation.tailNormal takes a normal
exit of the whole body at n+1 to a normal exit of its last term at n with
the same value and post-state. The intermediate state is existential.
This is deliberately one-way. It does not guarantee that a prefix
succeeds. Explicit returns and escaping block control remain excluded.

Run ruby overload_scope.rb FILE LINE for a line with two nested additions.
This checks sensitivity of the local project reader, not the cause of a
particular recorded change. Inject one dynamic argument at a time and
vary the declarations. The whole-body overload guard can discard a
method whose final expression has no such call. Conversely, agreement
on one visible declaration does not justify retaining the result.
P-SCOPE requires actual checker node types and declarations and a matching
reader revision to transfer a sensitivity observation. Withdraw on source,
environment, argument type or reader changes. A constant type supplied
by the fake typing object has no significance as a return prediction.

The URL regression additionally requires Action Pack 8.1.4.1. P-OWNER
separates the receiver and each internal selector's owner, parameter
shape and source location. Matching outer definitions and equal values
do not permit reusing the dispatch table. Revoke on singleton overrides,
method changes or generation changes even at an unchanged location.
The fixture checks distinct owners and an arity error on a controlled
fallback. It does not establish freshness across reloads.

### Non-array iteration

The stream regression requires sqlite3 2.10.2. StreamLower opts in at one
file digest and byte range supplied by the fixture. It selects sendBlock
instead of array each. The shared default and Body evaluator are unchanged.
The original IR provides a negative control. The finite world supplies
one statement, a fixed read-only row stream and a successful close on
normal completion. The trace checks the empty bind return and all statement
closures. Object identities and the query are abstracted by fixed tokens.

P-STREAM requires the pinned implementations, unary finite iteration in
the specified order, successful binding, no intervening changes or failures,
normal callbacks without nonlocal exits, and successful cleanup. Revoke on
any change to those contracts, row conversion, dispatch, native extension
or query shape. This is a fixture assumption, not an assertion that the
database driver obeys it generally. With an escaping callback, refuse
the first invocation. No callback occurs on an empty result. A block
can therefore give a closed result set or a break payload; its presence
alone cannot establish a single result class. Exceptional cleanup and
stream interleaving require additional rules.

Cleanup.effect describes the existing ensure node. A successful cleanup
preserves a known exit and its own post-state. A failing cleanup overrides
the pending exit. Cleanup.unavailable propagates analysis failure, not a
Ruby exception. The four callback checks compare a normalized fragment
with actual calls, including two controlled post-close exceptions.
P-FRAGMENT assumes the break targets this method call, the statement is
still open and the only relevant cleanup effect is the observed close.
Withdraw if control crosses a different handler, the target changes or
cleanup has other effects. No full-body desugaring theorem is claimed.
The original two unknown whole-body cases remain unknown.

SingleYield.complete identifies the completion call for one permitted
yield to a single binding with a local argument and no additional block
locals. SingleYield.normal composes a normal callback with a completion
that returns its answer. StreamFixture matches this outer tree using
Translation.same. P-ONE requires the entry to leave projected state
unchanged, one yielded value, an actual normal callback answer from
yieldOne, and a completion preserving that answer. Revoke on arity,
state or control-flow changes. This sufficient condition is not an
inversion of arbitrary normal exits or a proof of the callback itself.

### Nil-only return candidates

| Rule | Candidate | Required evidence | Model | Finite check |
|---|---|---|---|---|
| Reader after native initialization | nil from Ruby writes | P-NATIVE | Reassigned.fieldAfterWrite | HTML parsing |
| Local read after captured or loop assignment | nil from initial value | P-REACH | Reassigned.captured, Reassigned.shadow | selection, class lookup, boundary and simulated idle |

Run bash reassigned.sh with MRI 3.4, Steep 2.1.0 and the gem versions
pinned in reassigned_test.rb. The idle check calls the real method with
a fake condition and response, without a socket. The native check reads
the installed C source and observes readers. Neither establishes binary
correspondence. The consumer checks supply disputed inputs directly to
Results.verdict. They do not reproduce the generation pipeline.

P-NATIVE requires coverage of all writes reaching the reader, including
native, reflected and aliased writes. Withdraw nil-only conclusions on
unknown writers, extension or layout changes. Track the receiver instance.
P-REACH requires all reaching assignments on normal exits, including
captured updates, loop back edges and cleanup. Invalidate callers too.
Revoke on changes in lexical binding, dispatch, control flow or callee
summary. An empty diagnostic set does not discharge the obligation.

Run ruby reassigned_scan.rb ROOT ... to count a syntactic pattern:
a nil assignment outside loops, a later nested write of a non-nil
expression to the same lexical slot, then a read outside loops. The
written expression may evaluate to nil. Traversal order does not prove
reachability. Compound assignments, indirect effects and forwarding
callers can escape the screen. Never use a negative result as proof.
The Lean statements concern projected storage and restoration after a
normal callback. No loop fixed point or native implementation is verified.

EachExit.refute gives a counterexample inside the existing evaluator,
independent of the checker. For the exact three-statement tree with a
single captured write, zero elements leave nil, one yields that element
and two yield the second, at every fuel of at least five. The checker
matches the emitted sample against that tree. P-EACH assumes ordinary
finite array iteration, no overrides and no concurrent mutation. Revoke
on dispatch or storage changes. This fixture has no successful external
send. No claim is made for other lengths or arbitrary Ruby blocks.

### Defined instance fields

Run bash defined.sh [source roots] from this directory. definedField is a
new zero-child IR node. Rebuild Body and its dependents. Existing World,
State and Allows types are unchanged. The previous parser's unsupported
rows need regeneration. Only a direct instance variable is accepted.
The evaluator checks key presence, not the truth of its stored value.
MRI returns the string "instance-variable" for a present field.

DefinedField.hit handles every stored value without evaluating the RHS.
DefinedField.miss assumes normal RHS evaluation, projects the updated heap,
and overwrites the same key. Both theorems concern a two-statement cache.
P-PRESENCE requires an exact field domain for one receiver, with explicit
entries even for stored nil. A missing field in an incomplete projection
is insufficient. Withdraw on receiver changes, external writes, deletion,
frozen storage or incomplete heap evidence. The cache theorems do not
prove mode transitions, identify actual send targets or verify parsing.
Symbolic tests use only controlled sends. The application check compares
the outer tree, leaving the RHS opaque.

### Broader reassignment screen and local addition

Run ruby exposure_test.rb and ruby exposure.rb ROOT ... . After each
definition count, the first triple counts repeated ordinary writes in
nested contexts, those followed by a read, and direct local exits among
the latter. The second triple includes parameter initialization and
compound writes. Rescue and ensure count as nested contexts. This is a
syntactic exposure screen with possible mutually exclusive writes and
unreachable code. It does not resolve forwarding, multiple assignment,
or indirect uses. No count is a prediction of product withdrawals.

Local += reads the old value before the RHS, invokes + on that value,
and stores the normal result. The arithmetic fixture supports ordinary
integer addition and the integer plus nil exception. P-ADD requires the
actual call target, error and heap effects. Withdraw if the operator,
coercion, dispatch or evaluation order changes. No operator result is
assumed in the shared evaluator. Run ruby compound_test.rb with Body
on LEAN_PATH. The generated source tests only fixed synthetic strings.
Other operator assignments still fail closed.

The local addition example also requires a dynamic regexp. Only slash
delimiters without flags and unchanged ASCII literal segments around
embedded statements are admitted. The evaluator builds the string then
dispatches a compilation request. P-REGEXP requires compatible encoding,
conversion, compilation result or exception and side effects at this
site. Revoke on changed source, encoding, conversion or engine semantics.
Pattern.absent preserves the state after interpolation and refuses an
unavailable compiler. No matching or compilation algorithm is verified.
Run lean Pattern.lean and ruby pattern_test.rb with Body on LEAN_PATH.

### Multiple assignment to simple slots

Run bash unpack.sh [source roots]. Rebuild Body and downstream modules.
The unpack node has a single RHS followed by localSlot or fieldSlot nodes.
The RHS runs once. A trailing comma is supported. Nested, rest, index and
setter targets are rejected. The expression returns the original value,
including when conversion yielded a different array.

P-ARRAY requires an accurate array projection or a site-specific
unpack.to_ary contract. For non-arrays, nil from the contract denotes
no conversion, an array supplies the elements and an exception carries
post-conversion state. A malformed conversion must be reported as the
actual exception by the contract. Missing evidence yields unknown.
P-SLOTS requires slots: permission for this receiver and site, total
unintercepted writes and no alias interference. Revoke on receiver,
freezing, dispatch, storage, conversion or source changes. A missing
permission after conversion does not roll back conversion effects.
Symbolic re-emission treats synthetic scalar inputs as non-converting.

Unpack.array assumes the scatter result. Unpack.raised preserves conversion
effects without writing targets. Pair and last are fixed shape checks.
No claim covers arbitrary assignment targets or parsing correctness.

### Ordered rescue clauses

Run bash unpack.sh with source roots, export its final build path as
LEAN_PATH, then compile Clean, More and Reassigned in order with
lean -DmaxHeartbeats=3000000 -o "$LEAN_PATH/$mod.olean" "$mod.lean".
Run lean Rescue.lean and ruby rescue_test.rb. Rebuild all Body clients.
The new rescueCases node handles named constant patterns in order with
an optional local target. Bare rescue still uses World.standardError.
A failed pattern continues in the post-test state. A selected action
runs outside the protected region. Missing matching evidence stays
unknown. The existing ensure wrapper handles subsequent cleanup.

P-RESCUE requires the exception projection, constant resolution, a
valid class or module check and actual === dispatch with side effects.
Revoke on changes to constants, exception ancestry, match methods or
binding. Exception identity and backtraces are not established by the
fixture's message projection. Splat, retry, else, nonlocal targets and
dynamic patterns are outside this rule. Symbolic re-emission uses mock
class tests, never actual application exception definitions.

### Multiple required block parameters

Run bash ordered.sh [source roots]. A non-lambda block with two or more
distinct ordinary required parameters binds a fresh internal tuple and
unpacks it before evaluating the original body. The existing sendBlock
slot list marks shadowed names. TupleSlots.scope proves the lookup rule
for the restoration expression, including absence of a prior binding.
The theorem alone does not establish control flow through every iterator.

P-TUPLE requires the stream contract to supply a single yielded argument
per callback or a proven equivalent packed representation. Array and
conversion, write and completion premises still apply. Withdraw on
changed yield shape, lambda semantics, aliasing or effects that invalidate
the finite stream. No general multi-yield, rest or default binding rule
is assumed. Symbolic probes print explicit block-local declarations.
Mock rescue clauses catch only the synthetic RuntimeError class so that
unmodeled harness failures are counted rather than handled as program
exceptions. The real MRI handler probes retain their own class checks.

### Explicit double splats

The final step of ordered.sh checks keywords. mergeHash and mergeKeywords
build ordered entries with a separate keyword flag. A later value replaces
the earlier value at the same position. Symbols and strings are distinct.
Only ordinary symbol and string keys are supported. On MRI 3.4 nil contributes
no entries. A non-hash, non-nil value needs a double.to_hash site contract.
A missing conversion or unsupported key yields unknown. An explicit empty
keyword channel must be interpreted by the called-method contract according
to the Ruby version, including omission when appropriate.

P-KEYS requires ordinary Hash semantics, unique projected source keys,
compatible encodings, accurate conversion and keyword binding, and no
unmodeled mutation during expansion. Revoke on identity comparison, key
method changes, aliases that modify inputs, runtime or binding changes.
No claim covers arbitrary keys, anonymous forwarding or user-defined
equality. The symbolic printer uses a controlled scalar conversion failure.

### Joining producer evidence to translation witnesses

Run ruby gem_sites.rb GEM_ROOT ROWS.jsonl with Translation on LEAN_PATH.
Use one return per explicit def. Each JSON object supplies lemma, file
(relative path), sha256 (whole file), line, owner, singleton (boolean),
name and type (return type). Optional applications is an array of
objects with a unique event ID in event and a producer rule name in rule.
Run ruby gem_sites_test.rb for a pinned library example and synthetic
controls. No producer trace is bundled with the example.

The syntax histogram counts each kind once per selected definition.
The rule histogram counts only supplied application events and is null
when absent. Check the traced denominator before ranking rules. Duplicate
identities and stale source are rejected. A missing witness remains in
the denominator. Accessors without a def and overloaded rows need a
different join. P-TRACE requires trusted provenance, version and lock,
complete unique event identities, unambiguous lexical ownership and
actual dependency evidence. Withdraw on any input change or missing
link. Syntactic type parsing does not validate a return or its provenance.

### Selected Rack return bodies

Run bash gem_bridge.sh SELECTION.tsv from this directory. The input is
a pinned, headerless four-column export with an owner and method,
return type, relative source location, and terminal syntax. It includes
generated declarations which are kept outside the explicit-def count.
This export carries no rule events. The ranking is by terminal syntax.
The join checks the export digest and a sorted manifest of installed
source files, not the producer's original result database.

GemTerminal.empty establishes nil and unchanged state for an empty
body after binding. GemTerminal.sent uses a checked no-return subset
and provides the normal dispatch edge with its final heap. Neither
proves the selected target obeys its advertised return type. P-ENTRY
requires successful binding of actuals and defaults, unchanged selected
definition and accurate constant and receiver resolution. Revoke on
override, delegation, argument binding, source or dispatch changes.
A subclass hook returning false refutes an unrestricted nil family.

The controlled wrappers substitute a local method for the terminal
send. No network requests are made. The empty hook is checked in both
test worlds. The mutation tests change only the proposed IR. Matching
trees do not establish that both parsers are correct.

TailExit.lastStep partitions normal outcomes of a statement sequence:
an explicit return from the prefix or normal prefix completion followed
by the last term. localExit uses the final local store. conditional and
call retain early returns from predicates and argument evaluation.
explicit strips a return wrapper at the method outcome boundary.
TailSites checks only the outer form, sequence length and local name or
selector when present. Its counts overlap complete witnesses. Do not
add them or infer a return type from a terminal tag. P-TAIL requires
the entire lowered prefix and all subexpressions to correspond to the
original source. Withdraw on changes to control, binding or dispatch.

### Additional body forms

Constant keys use the ordered entry merger. P-KEY requires ordinary String or
Symbol keys, stable equality and hash behavior, and correct lexical resolution.
Withdraw on mutation, lookup changes or overridden core behavior. Missing
resolution stays unknown. Instance variable += reads before evaluating its RHS
and writes only on successful dispatch. P-WRITE requires a writable ordinary
receiver and correct dispatch including exceptional post-state. Withdraw on
freezing or method changes. Modifier rescue reuses the default handler.
P-CLASS requires StandardError classification and is withdrawn on hierarchy
or matching changes. These are lowering assumptions, not parser theorems.
Run ruby gem_more_test.rb with Body.olean on LEAN_PATH.

### Last element of a stable each

With Body.olean on LEAN_PATH run lean LastEach.lean and ruby last_each.rb.
LastEach.noFallthrough applies to Body.block, before method-level return
normalization. P-EACH requires standard permitted Array iteration over a
stable nonempty sequence. Withdraw on mutation, empty input or dispatch change.
P-NOBREAK excludes a break at any element in every state. P-STOP excludes
normal and normalized next results at the last element in every state.
Withdraw either when its control-flow obligation fails. Earlier repeated
values may exit before the last element. Exit.unknown is still possible.
No source equality, exception classification or RBS inclusion follows.
The differential control observes the method outcome and final field,
projecting a RuntimeError to its message.

### P-REACH precision rule

For a local read, retain the first-write type T only with all of:

* P-INIT. A typed first write dominates that read or the initial slot is
  independently proved in T. Withdraw on skipped initialization or new paths.
* P-COVER. Enumerate every subsequent write to that lexical slot that may
  reach the read, including ordinary writes, blocks, loops, rescue, ensure,
  lambdas and implicit bindings. Shadow slots are distinct. Withdraw for
  unknown effects, incomplete scope or source mapping, or an untracked write.
* P-RHS. Each site has a checked value type S and a sound S <: T check.
  Missing, skipped, untyped or dynamic escapes fail even if the checker
  reports compatibility. Withdraw when types, checker or contracts change.
* P-CLEAN. The entire def was checked without diagnostics. Withdraw on
  skipped checking, stale results or any diagnostic.

If any obligation fails, keep the affected result untyped. Reach.accept
consumes flags supplied by the caller. Reach.preserved covers arbitrary
sequences of writes to one local, with repetition, skipped sites and arbitrary
order. Application to Body.run requires the actual final read to equal the
replayed read. This projection, checker soundness and AST correspondence
remain external. A later narrowing needs separate justification.
Run bash reassigned.sh for the original fixtures and the precision matrix.

### A closed integer counter

Run bash counter.sh. Counter.result proves the full fixed tree at fuel 12
returns the input length and records that integer in the captured slot for
any list of modeled values. P-COUNT assumes the precise binding and body
shown in counter_test.rb, stable standard Array iteration and ordinary
Integer addition. Withdraw on control-flow, scope, collection mutation or
dispatch changes. The fixture world interprets its only binary send as
addition regardless of the key. Never apply it to an unchecked tree.
The comparison uses site labels from the same lowerer. P-SOURCE requires
independent origin and selector validation before external use. Revoke it
on source or toolchain changes. This does not validate application bodies,
checker flags, arbitrary callbacks or narrower flow types.

### Counter use sites

With TailExit.olean and Body.olean on LEAN_PATH run lean CountTail.lean.
Run ruby count_sites.rb FILE METHOD FILE METHOD in a fresh process only.
Both file and method digests are checked before evaluating the methods.
The process supplies private constants for directory and file operations
and a temporary string method. No application boot or durable writes.
P-SITES requires unchanged trees and site order, simulated receivers,
all matching entries and the specified action and terminal contracts.
Withdraw on any change. Only the normal value or exception message,
counter and completed action count are compared. The fixture does not
model general regex matching, persistence, redirects or all side effects.
P-TAIL requires no early return from the prefix or call inputs. Withdraw
on control-flow changes. CountTail.sent then identifies the final send
as the source of the normal value. A counter read earlier in the method
does not by itself establish the return type.

### Local counter certificate

Run bash count_sites.sh FILE METHOD FILE METHOD in the order of the
pinned inputs. The second body now has a CountTail.localCount row.
The first has a terminal send and must fail the local shape check.
The local row checks the initial zero, distinct binder, each, increment
and final read with Translation.same. Site labels come from lowering.
P-SELECT requires the receiver computation to return the selected array
and preserve zero. P-STEP requires every yield on a selected value from
any state with an integer counter to succeed with that counter plus one.
P-ITER requires permission for stable ordinary Array iteration.
Withdraw on a selector or dispatch change, alias mutation, an exception,
a skipped increment or control transfer. The theorem allows unrelated
locals and heap changes. It proves a successful execution under these
hypotheses. The shape checker does not discharge them. Failed effects
are covered only by finite comparisons. The experiment includes zero,
one and three nonmatching entries before the matching entries.

### Fallible counter actions

CountTail.partialCount retains P-SELECT and P-ITER. Replace P-STEP with
P-PARTIAL: at each selected value and integer counter, the modeled yield
either succeeds and increments once, raises without changing the counter,
or encounters an unknown edge. Withdraw on early return, break, skipped
increment or an effect that raises after incrementing. For example a
single increment followed by a raise leaves one, violating the strict
bound for a singleton. Heap changes are unrestricted.
The theorem concerns the full local tree after successful selection.
Normal return fixes both result and local to the selected length. On a
raise the local is nonnegative and strictly smaller. Unknown has no
postcondition. The missing-action tests check a stronger fixture-specific
property of partial state and are excluded from MRI counts.

### Deriving the callback obligation

CountTail.callStep supplies MayFail for a call followed by a unit
increment. Instantiate partialCount at the corresponding fuel (the
callback has fuel n+4). P-BIND requires a named parameter distinct from
the counter. P-INPUT requires receiver and argument evaluation together
to preserve the counter and exclude nonlocal returns, break and next.
P-PLUS requires the addition site to return the successor with unchanged
heap for every integer. Withdraw on shadowing, changed argument effects,
control transfers or dispatch changes, respectively. P-SELECT and P-ITER
still apply. In Body.World, sends can change the heap but cannot directly
edit caller locals. Revoke this model for reflective local mutation.
The action send itself can return any value, raise after changing the
heap or be absent. The latter stays unknown. The differential test now
includes actions which record an effect before raising. In those cases
the effect count exceeds the captured counter by one.
