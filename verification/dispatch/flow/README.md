# Conditional reachability of private forwarding calls

Only generated fixtures with one external entry, a fixed class and exact
self dispatch are modeled. A source file alone cannot establish those
conditions. No hooks, concurrent writes, reflective mutation, refinements,
resource exhaustion or overridden operations are modeled. No RBS is shipped.

The input partition splits each external parameter by Ruby truthiness.
Reuses of the same local share its value. Local writes and effectful
guards are unsupported. Payloads of unknown class veto the projection.
A frame is a method and its complete argument tuple. For frame i, atom
2i means entered and 2i+1 means normally completed. A later call requires
completion of every preceding call in the selected sequence. The least
model admits finite derivations only. A recursive call can be reached
without proving a normal return. Unvisited observations supply no rules.

JSON records the source and digest, byte offsets, guard tests (position,
value, truth, excluded offsets), frames, Horn rules, proof ranks and edges
(caller frame, site, target frame, first formal copied, rule number).
Blocked edges lack a derivable prerequisite. Frames include potential
states, so use live and active for the projection. A method absent from
the projection receives no type. Reach.lean proves exactness for supplied
ground rules. It does not certify source decoding, the compiler, the
Ruby interpreter or completeness of real-world inputs. Replay requires
regenerating the rules independently of any untrusted witness.

Run from the checkout with Ruby 3.4.8, Prism 2.1, Lean 4.36 and Scarp 0.1.0.

~~~sh
ruby verification/dispatch/flow/check.rb
ruby verification/dispatch/flow/export.rb tmp/flow
ruby verification/dispatch/flow/diagnostic.rb
~~~

For the comparison put the added files and updates from 1522 comments
4bc2cdbc cde001cd 2ef0acc4 3def2368 7f1a989f f666fecf in tmp/two
(patch -p3 in that folder). Check result_graph.rb a8d1f64a, minimality.rb
70dd9da6, forward_frames.rb 8c5c843c, recursive_formals.rb 0b5f6a4c.

~~~sh
sed -n '/^module RecursiveFormals/,/^end$/p' tmp/two/recursive_formals.rb >tmp/two/equations.rb
bundle exec ruby -Ilib verification/dispatch/flow/pair.rb tmp/two
bundle exec ruby -Ilib tmp/two/forward_frames_test.rb
bundle exec ruby tmp/two/minimality_test.rb
lean tmp/two/Minimality.lean
~~~

The narrow fixture projects Integer for visit and Integer or String for
carry. The ordinary union equations alone lose the guard correlation.
The independent ForwardFrames check already distinguishes that case.
The extra cases cover correlated external inputs and nonreturning calls.
Even a false literal type on the control formal leaves an argument type
error at 6:10 in Scarp. Keep the checker gate and unresolved signatures.

## Shop and the shared inventory

Restore the 1523 permit files as in ../permit.md under tmp/paths instead
of tmp/one. Keep the tmp/metrics link and link tmp/targets to ../verification/targets.
Apply additional hunks only for api_demand.rb, source_roots.rb,
permit_context.rb and permit_archive.rb in chronological order, including
the earlier api_demand.rb additions. Full sequence for those four files

    143dbe11 0fcfbb72 cf48e928 0f85a2ed 92b9fa4c 47d16586 9b25cf81
    2b37a81c b6a52880 8597ae57 54670c59 1c3cfa42 108d8d25 88090ca4 0368d70c

Check respective blobs cfc92ae0 3dae9e0e 22081eba 0dda8fce. Restore
1524 acfe3dba, ded2e326 and fba524e9 for Permit.lean, State.lean and
check.rb in tmp/permit, and a2efe532 in tmp/wire. Use unbundled Scarp
on PATH and separate frozen root and shop bundles.

~~~sh
ruby verification/dispatch/flow/tail_test.rb
ROUTES="$PWD/tmp/paths.json" bundle exec ruby -Ilib -Itest verification/dispatch/flow/shop.rb tmp/paths
(cd test/fixture/shop && RAILS_ENV=test DATABASE_URL=sqlite3::memory: bundle exec ruby -r ./config/environment ../../../verification/dispatch/flow/permit_run.rb ../../../tmp/paths)
ruby verification/dispatch/flow/wire_shop.rb tmp/wire/wire.rb tmp/paths tmp/paths.json tmp/wireout
export LEAN_PATH="$PWD/tmp/permit"
for f in permit/Permit permit/State wire/Inventory; do
  lean -o "$LEAN_PATH/${f##*/}.olean" "tmp/$f.lean" || exit
done
lean tmp/wireout/Shop.lean
~~~

Tail mode only follows copies of parameters along one selected send per
frame. Terminate at the receiver expression before method lookup. Four of
eight input truth partitions select parameter 1 (zero-based). The other
four bypass this call. Parameter 2 cannot supply the receiver through this
path, but it can alias parameter 1. No class follows from that position.

The test uses the fixture file manifest independently of the boot lists.
Deleting the writer from both lists and also removing the file and
recomputing input hashes defeats internal agreement but leaves a mismatch
against this fixed manifest. The manifest has no global completeness claim.
The emitted unknown origins describe required source spans, not actual
helper dispatch. The Lean positive control is separate and hypothetical.
No certificates are produced for the full Rails application.

## Receiver after a recursive call

~~~sh
ruby verification/dispatch/flow/export.rb tmp/flow
ruby verification/dispatch/flow/stamp.rb tmp/stamp
LEAN_PATH=tmp/flow lean tmp/stamp/Stamp.lean
~~~

The observer experiment treats the integer-returning constructor product
as a fresh nominal type and the send as a separate frame. The model gives
observers effect-free normal completion. A foreign receiver vetoes the
whole projection, so a continuation relying on an unknown observer cannot
authorize a change. Falsey and truthy each denote an unknown external
payload. The bypass fixture has an external false-entry and a nominal
true-entry. Only the latter reaches visit, but both reach stamp. The loop
fixture cannot complete the first call. Changing its literal guard to an
external parameter restores a returning path to the foreign send.
A conditional receiver check does not certify lookup, edits or rename.

## Existing shop and installed library code

GuardWindow starts at a local read and follows only uninterrupted uses
of that same local through conditional expressions to a receiver read.
The conditional model requires a stable binding throughout this segment.
It makes no claim about reaching the initial read or completing argument
evaluation, and no claim about method identity. A line callback can violate
stability even when the text has no intervening operation.

~~~sh
ruby verification/dispatch/flow/windows_test.rb
ruby verification/dispatch/flow/windows.rb $(git ls-files 'test/fixture/shop/app/**/*.rb') >tmp/shop_windows
shopt -s globstar
ruby verification/dispatch/flow/windows.rb tmp/shopbundle/ruby/3.4.0/gems/*/lib/**/*.rb >tmp/gem_windows
lean -o tmp/flow/Window.olean verification/dispatch/flow/Window.lean
ruby verification/dispatch/flow/window_replay.rb tmp/shop_windows tmp/gem_windows >tmp/flow/Windows.lean
LEAN_PATH=tmp/flow lean tmp/flow/Windows.lean
~~~

This census uses installed files, excluding parse failures. The Lean
examples check three Boolean classifications per selected site. They do
not validate the source locations, extractor or stability obligation.
Regenerate the census from the specified inputs before replay.

## One receiver evaluation

~~~sh
ruby verification/dispatch/flow/navigation_test.rb
lean verification/dispatch/flow/Navigation.lean
ruby verification/dispatch/flow/navigation.rb $(git ls-files 'test/fixture/shop/app/**/*.rb') >tmp/shop_nav
shopt -s globstar
ruby verification/dispatch/flow/navigation.rb tmp/shopbundle/ruby/3.4.0/gems/*/lib/**/*.rb >tmp/gem_nav
~~~

Condition on the value already produced by the receiver expression. On
nil, a contiguous chain of safe sends skips those sends and arguments.
An ordinary send breaks the implication. False is non-nil. No stable
local across two reads is needed. The receiver expression may itself
execute arbitrary code. In Current#customer_name, the nil outcome of
customer rules out the name send for that branch only. No distribution
or global receiver fact is inferred. The Lean model concerns normal
expression evaluation and does not cover defined? probes.

## Nullable recursive observer

With the same tmp/two inputs as above, Scarp 0.1.0, the root Steep bundle
and tydy e1f45bf, run from the repository root. The two scripts regenerate
their own controlled programs. Use a scratch output directory.

~~~sh
d=verification/dispatch/flow
mkdir -p tmp/flow
lean -o tmp/flow/Reach.olean "$d/Reach.lean"
ruby "$d/safe_replay.rb" tmp/safe tmp/two
LEAN_PATH=tmp/flow lean tmp/safe/Safe.lean
TYDY=/path/to/tydy ruby "$d/safe_rename.rb" tmp/safe tmp/two
~~~

The safe receiver test partitions external inputs as nil, false and
truthy. Nil remains a possible parameter even when its observer send
is skipped. False sends the message. A previously combined falsey value
is refused at a nil test. Unknown external receivers veto projection.
The second solver checks the projected observer inputs. Its equations
depend on the generated active graph. Lean checks the supplied graph
and the 19 selected edges' prerequisites and targets. Ruby checks
whether each carry frame has the expected receiver edge.

All argument and result slots initially use untyped in a hand-built
scaffold. The eight controls are generated, closed fixtures. Only the
three conditional cases enter the subset search. Try each nonempty
subset of the already derived types. Keep the other slots untyped.
Require both checkers to pass and Scarp to resolve the safe send to
the intended declaration. Run strict rename on the largest qualifying
subset in a disposable directory, verify the exact source and signature
changes, rerun both checkers and compare nine executions per fixture.
The five held cases never receive speculative signatures or edits.

When nil bypasses visit, the precise pair visit(Token), carry(Token | nil)
produces a diagnostic at 9:10 in both checkers. Emitting only the carry
slot suffices for this rename. This relies on the same closed inputs even
when a slot is omitted from output. It does not justify ignoring flows
from untyped code, a production signature, or a real application rename.

### Shop Writer follow-up

~~~sh
TYDY=/path/to/tydy bundle exec ruby -Ilib -Itest verification/dispatch/flow/safe_shop.rb
~~~

Use the independent frozen shop bundle and unbundled Scarp on PATH.
The test adds two generated services to a disposable shop, preserves its
attribute configuration, and disables types_from_bodies to isolate the
initial Writer skeleton. The normal settlement pipeline is not run.
Only this copy receives full and partial signature probes. Scarp checks
the complete shop. The existing diagnostics must match by file and full
content after projection and after strict rename. This is a different
checkout and configuration from 1522's integrated runs.

The four internal sends to visit and carry are matched by file-relative
range and declaration, including two on one line. The negative controls
delete, duplicate and redirect each record and change a literal without
moving the send. This test uses an ASCII fixture with a known file split.
Alignment is necessary but cannot rule out an external entry, hidden
dynamic dispatch or changes after the snapshot.

### Boundary counterexamples

Run ruby verification/dispatch/flow/entry_probe.rb tmp/safe tmp/two.
The same relay bytes and internal locations admit private sends, bound
methods, a public alias, super from a subclass and a singleton override
from outside the supplied fixture. Each can introduce an object with
different stamp and mark results. The substitution is hypothetical in
these cases. No checker is asked to certify the augmented programs.
The closed control is unchanged. Until the entry set and dispatch are
established independently, do not reuse the conditional result on an app.
