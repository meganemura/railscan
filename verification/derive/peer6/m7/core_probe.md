# Core overload control

Isolated synthetic checks, Ruby 3.4, RBS 4.3.0, Steep 2.1.0 and scarp 0.3.2.
Use a fresh output directory and unpack sigtap 0.1.0 (gem SHA256
3a201ac0983abfe2a4131d0b63916e83817ad576669978a483a634c5fa9112df).

    d=verification/derive/peer6/m7
    ruby "$d/core_probe.rb" tmp/r91/corep2
    ruby -Itmp/r91/tap/sigtap-0.1.0/lib "$d/core_trace.rb" tmp/r91/ct2.json

Expected trace SHA256 f2502bd34b242b002bfd11bbc4dacd905834287180e7fda69c39a5f52bd5fca3.
Columns are target, supplied positional classes, entry local classes,
return event class, caller result class, recovered acceptance, supplied
acceptance. Both checks use the event result, ordinary return flag and
both block possibilities. Uses sigtap readings and errors_of against core
definitions, without its sampling, exception tracking, cache or app plans.

The consumers diagnose the same 12 lines out of 28. Count omitted and
count supplied (including an untyped expression) are distinct. No claim
about arbitrary splats. Five of eight trace failures disappear with actual
arguments. In particular Time.new(2024) synthesizes precision even when
the caller did not pass it. Two break exits expose nil to a return event
despite an integer at the caller. Do not reinterpret break as ordinary
return or suppress every nil. Pathname is accepted by Ruby require while
the core String contract rejects it. No product change or official run.

The subsequent 18 lines contrast *[], *[1], and an untyped splat.
Both consumers reject the valid array sink with *[1] at the splat
(Array[Integer] versus Array[[int]]), and cannot select an overload
with an unknown splat. These are static controls, not evidence that
a particular recorded call used a splat.

Run lean on TraceEvidence.lean. If the actual call is among candidate
readings, universal rejection implies rejection of the actual call,
and universal acceptance gives the dual result. An empty candidate set
cannot satisfy this premise. Existence of one passing interpretation
is insufficient for confirmation. The nil event alone cannot separate
ordinary nil from a break in the two-exit model. No completeness claim
for the trace decoder or the runtime checker is made.

### Ordinary loop returns

    lean "$d/LoopExit.lean"
    ruby -Itmp/r91/tap/sigtap-0.1.0/lib "$d/loop_exit.rb"
    ruby "$d/loop_consumer.rb" tmp/r91/loopconsumer2

LoopExit.exactBound and bottom model finite ordinary returns from a loop
whose only returning rule catches StopIteration and returns its result.
A block break exits the call expression separately. No termination or
Ruby lowering theorem is assumed. For bottom to hold there may be no
reachable caught stop. The Ruby probe observes rescue inside loop for
explicit StopIteration and exhausted next. The latter returns an Array
both at the event and to the caller. Thus the missing ordinary return
is a core contract gap even with perfect argument recovery. With the
same runtime argument to an Integer sink, both consumers reject the
direct array but accept the exhaustion expression. Scarp records bot.
Trace rows without exit evidence cannot identify which mechanism fired.

LoopExit.resultBound specializes to a finite, unmodified enumerator
consumed only by next. Under these assumptions Enumerator[E,R] supplies
R on exhaustion, independently of E. Five enumerators yield the same
integer then return distinct results including nil and false. Changing
the block to break, rewind, rescue or call another enumerator invalidates
this specialization. Neither source recognition nor signature generation
is part of the proof.

    ruby "$d/core_sites.rb" verification/targets/lobsters tmp/r91/lbcore.json
    ruby -Itmp/r91/tap/sigtap-0.1.0/lib "$d/core_controls.rb"

Local syntax inventory c708ba08888787ce64c6248a55ce1c422888777fdc0f8350b6d67fc47d3c69d1
covers 136 app Ruby files and 111 matching sends. No direct loop or sample.
Names do not identify dispatch or runtime provenance. Two of three times
sites (Invitation and InvitationRequest) use nonlocal return. The reduced
control produces a nil event rejected under ordinary return semantics.
Stats uses three positional Time arguments. Recovered defaults fail
where actual arguments pass. These are possible mechanisms only.

### Synthetic drain readback

    export LEAN_PATH=tmp/r91/loopread2
    mkdir "$LEAN_PATH"
    lean -o "$LEAN_PATH/LoopExit.olean" "$d/LoopExit.lean"
    ruby "$d/drain_read.rb" "$LEAN_PATH"

candidate.rbs SHA256 1ea8b5b92a74b28704074a78b2c171cc6d7b7aed4b4fd8436733fb3361458d14.
Three synthetic fixtures only. A second pass reconstructs canonical Ruby
from Prism literals, requiring a fresh homogeneous array and one next
send per iteration. Five source variants are excluded. Twelve substituted
return declarations fail exact comparison. LoopRead.readback assumes the
terminal type is valid and the decoded names have fixed meaning. The
Ruby check of Array#each and specialization to self, standard lookup,
absence of mutation, StopIteration correspondence and RBS parsing are
external. No Lobsters credit or product change.

LoopRead.literalResult further specializes the generic readback theorem
to a vector of tags extracted per literal. With self as the terminal
vector, the checker derives array membership and no longer takes terminal
membership as a premise. It rejects nine further edits including paired
changes to terminal and output, mixed evidence and empty evidence.
Correspondence of tags to the actual literals and the each/next model
remain assumptions. A consistent replacement of all evidence cannot be
detected by the Lean row checker alone.

LoopRead.linked adds a whole-file guard above the row check. Lean reprints
the source and RBS from a single ordered certificate, checks unique names,
and classifies the exact literal tokens (canonical natural numbers, quoted
lowercase ASCII words, booleans). Replacing the entire first row with
consistent boolean evidence, reversing the rows, or editing only the
signature fails even though all three local checks pass. Equality here
is for input strings read by Lean. This restricts trust in the decoders
for this grammar. It does not prove MRI parsing, method ownership, public
API semantics or the meaning of arbitrary RBS. The fixed class, fresh
receiver, normal dispatch and no mutation assumptions remain.

### Retry exits

    lean "$d/RetryExit.lean"
    ruby "$d/retry_exit.rb" verification/targets/lobsters tmp/r91/votesite4/candidate.rbs

The two pinned create_code bodies match a bare nonlocal return and
trailing raise. Both parsed declarations admit nil. Each isolated method
runs with zero through ten collisions using doubles. No DB is contacted.
RetryExit.exact characterizes when every ordinary caller result is nil.
State and attempt outcomes are arbitrary. Assume ordinary Integer#times,
no other nonlocal exits or overriding cleanup, and a tail that cannot
return normally. No totality, uniqueness, or MRI correspondence claim.
The nil event on times is not a nil postcondition for Integer#times.
These are two existing conditional declarations, no new slots.

### Presence versus value

    lean "$d/TraceEvidence.lean"
    ruby -Itmp/r91/tap/sigtap-0.1.0/lib "$d/time_readings.rb"

Each of four positional shapes uses omitted or explicit precision 9
and omitted or explicit nil zone. Ruby accepts all sixteen. Within each
group all nine entry locals agree. For the three non-string shapes the
supplied arguments pass exactly when precision is absent. For the string
shape all four pass. Dropping every 9 would hide genuine contract gaps.
TraceEvidence.lostPresence and sufficient model this finite table, not
the RBS implementation. A trace without keyword presence cannot determine
which non-string case occurred. Preserve uncertainty without call evidence.

### Source links and retry transfer

    export LEAN_PATH=tmp/r91/retry5
    mkdir "$LEAN_PATH"
    lean -o "$LEAN_PATH/RetryExit.olean" "$d/RetryExit.lean"
    lean --run "$d/RetryRead.lean" tmp/r91/votesite4/candidate.rbs verification/targets/lobsters/app/models/{invitation,invitation_request}.rb
    lean "$d/UntilId.lean"
    ruby "$d/until_id.rb" verification/targets/lobsters tmp/r91/votesite4/candidate.rbs

RetryRead checks the two source headers and unique exact body and RBS
fragments, rejecting twelve edits. Use with retry_exit.rb for whole-file
pins and parser ownership checks. Substring equality alone does not
establish Ruby semantics or exclude competing definitions.

ShortId uses until. For a guarantee across all start states, UntilId.localBound
reduces the postcondition to the accepting iteration. Assume standard
truthy allocation, the stated setter and getter behavior, and string
membership after initialization and successful validation. Collision
effects are arbitrary under those assumptions. Neither a ten-iteration
bound nor uniqueness is required. In 44 isolated controls only an alias
write of an integer to the winning candidate breaks the string bound.
The alias is deliberately exposed by a test hook. This does not show
that production code can obtain it. Five existing declarations are
re-read, with only generate covered by this composition.

### Time source controls

    export LEAN_PATH=tmp/r91/retry5
    lean -o "$LEAN_PATH/TraceEvidence.olean" "$d/TraceEvidence.lean"
    ruby -Itmp/r91/tap/sigtap-0.1.0/lib "$d/time_site.rb" verification/targets/lobsters

Eight canonical expressions including the Stats FIRST_MONTH call match
the supplied-argument checker (six accepted, two rejected). Three dynamic
expressions remain unknown. TimeSite proves round trip and a spelling
witness for the finite table. It does not associate a live event with
any particular site. Require matching caller evidence before attributing
a report to this expression.

### Caller ambiguity

    export LEAN_PATH=tmp/r91/retry5
    sed '/^def main/,$d' "$d/TimeSite.lean" >"$LEAN_PATH/TimeSite.lean"
    lean -o "$LEAN_PATH/TimeSite.olean" "$LEAN_PATH/TimeSite.lean"
    ruby "$d/time_consensus.rb" verification/targets/lobsters "$LEAN_PATH"

Run after Time source controls. Seven isolated files exercise eleven
TracePoint events and one empty candidate list. Four accept, two reject,
six are unknown. Two calls on a line may agree despite different spellings.
When precision differs, both events on that line remain unresolved.
TimeSite.applied assumes the actual spelling is covered. TimeSite.complete
proves no loss for nonempty unanimous groups. File identity, frame selection,
Prism locations and absence of indirect dispatch remain external. The
Stats expression is copied into a synthetic file, not traced in the app.

A second pass permits whitespace and one flat literal splat for the
same three numeric tokens. Six of eleven events become nine of eleven
with a verdict. The two conflicting events and empty group remain
unknown. Four additional ambiguous groups containing a dynamic argument
or additional keywords must remain unknown. TimeSite.refined makes the
equivalence of the normalized spelling to the actual call explicit.
This is a bounded control for Stats, not general splat inference.

### Array call shapes and pagination

    ruby "$d/array_choice.rb" verification/targets/lobsters tmp/r91/retry5
    export LEAN_PATH=tmp/r91/retry5
    sed '/^def main/,/^namespace ArrayChoice/{ /^namespace ArrayChoice/!d; }' "$d/ArrayChoice.lean" >"$LEAN_PATH/ArrayChoice.lean"
    lean -o "$LEAN_PATH/ArrayChoice.olean" "$LEAN_PATH/ArrayChoice.lean"
    ruby "$d/page_choice.rb" verification/targets/lobsters tmp/r91/votesite4/candidate.rbs

The syntax inventory has 84 absent counts and five explicit counts across
first, last and sample. These counts do not establish receiver identity.
Assume the actual site is covered, standard Array dispatch, successful
count conversion where required, and element membership at selection.
Nullability depends on emptiness at selection, not before evaluating
arguments. The xs.clear splat control demonstrates the difference.
The one-element result may itself be an array or nil.

The two pinned paginate bodies and five RBS edges per input match.
Dropping any edge breaks the local chain. ArrayChoice.paginate checks
the array component under a materialized element bound, ordinary first,
a Boolean comparison and a frame until return. afterWrites replaces
the frame with complete origin evidence and typed writes, including
implicit padding. Neither the interface implementation nor the effects
of Ruby dispatch are proved. No new slots or product changes.

PageTransfer.linked now checks the twelve parsed method types and
composes four receiver transitions and materialization with selection
and typed writes. Lean rejects replacing any one signature with untyped.
Ruby checks ownership, visibility and single overloads. Connecting the
interface meanings to the actual receiver states is a hypothesis. The
comparison must independently return bool. The theorem covers elements,
not Ruby control flow or field extraction.

Combined replay for drain, retries, time and array checks from repository root

    bash verification/derive/peer6/m7/core_replay.sh tmp/r91/core53 tmp/r91/votesite4/candidate.rbs tmp/r91/tap/sigtap-0.1.0/lib

Use a fresh relative output directory. The new candidate.rbs in this
directory is synthetic. The second argument is the pinned app input.
