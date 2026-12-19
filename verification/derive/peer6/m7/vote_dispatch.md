# Conditional overloads for Vote.on

After replay_paths.sh with the same checker setup:

    bash verification/derive/peer6/m7/vote_dispatch.sh tmp/r91/voted2 tmp/r91/pathfull2/wide.rbs

A normal no-op returns nil. Disabling counters forces nil. Otherwise a
present comment selects the comment result. If absent, a story selects
the story result. Both missing raises at the earlier id read under
ordinary dispatch. Assume ordinary keyword binding, stable locals,
no nonlocal interference and the two update_score_and_recalculate!
contracts. Before the branch the state may change arbitrarily.
The projection retains the old broad overload and adds four specializations.

VoteReadback.covers checks coverage of the three discriminating keywords
within the modeled input domains. everyApplicable proves the result bounds
of every matching row regardless of overload order. The adapter independently
checks the other keywords and arity. Trust still includes Prism, binding
to source, RBS parsing, decoding, dispatch, payload types and caller facts.
The probes do not establish these assumptions.

Reparse the full file (one changed definition), reject twelve corrupted
candidates and exercise the extracted method with doubles. 72 cases
include 18 raises. 45 synthetic consumer lines have 8 clean before and
19 after in both checkers, including no clean invalid String argument.
Seven direct app sends were enumerated syntactically. This is not evidence
that all seven have typed arguments or that all callers were found.
No new authored slots, product claims or rename authority.

## Projection at the controller sends

    bash verification/derive/peer6/m7/vote_site.sh tmp/r91/pathfull2 tmp/r91/votesite1

The first directory comes from replay_paths.sh. The second must be
fresh. Also see story_finder.md. Six sends reach Vote.on syntactically.
The seventh send is in Story and not a controller entry. The controller
fixtures run pinned methods with doubles, avoiding any external effects.

VoteStages.receiver needs scalar evidence or retained user plus a blocking
stage before is_gone?. Absence of Array#is_gone? cannot type the receiver
of that very call. It can filter the later Vote.on arguments. The proof
requires ordinary truthiness, correct target and stable instance variable
from guard to argument read. The selected result describes Vote.on inside
the method, not the response or an unconditional type at any earlier read.

VoteStages.compose joins the delivery condition, actual user and reason
reads and the selected overload. The truth of each effect summary is an
external obligation. All six sites qualify under the positive profile.
Only the three comment sites justify a pre-guard single-record receiver
from path keys alone. Removing user stability through the finder retains
two flag methods under the explicit premise that can_flag? requires User.
A later user invalidation loses all six. Removing reason preservation
retains the four non-flag sends. Removing both user witnesses loses all.
The user is read before the second params[:reason]. In the adverse
fixture the first reason passes validation and the second is an array.
No conclusion about unobserved dispatch or rename safety.

## Reason type versus reason validity

VoteFlag.delivered connects the effect check to the selected overload for
flag sends. Assume standard string-key lookup, successful validation on
the modeled table, a complete account of intervening parameter effects,
an authenticated user established by the later permission check and
preservation up to the user argument read. Require the chosen finder
and receiver conditions as before. The proof concerns only the normal
value returned by Vote.on. It does not justify a moderation action.

The second read needs String or nil. A definite string or a deletion
restores that type even if the validated value was overwritten. This
does not prove that a replacement is a permitted reason. A write to
a separate key is insufficient after an unknown mutation. In 85 short
traces with aliased ActionController::Parameters the criterion accepts
58 including 18 restorations. Unknown is witnessed with an array. The
failure theorem quantifies over the four-effect abstraction, not all
possible parameter implementations.

### Terminal expressions and initial votes

The same vote_site.sh replay checks VoteTail and writes tail.json. For each normal
return, model all prefix effects by a free intermediate heap. Assume standard
dispatch, the indicated final expressions, no intervening nonlocal return,
perform_later returning false or a job, find_or_create_by! returning an instance,
RecordNotUnique rescue yielding nil, and filter_map collecting exactly the
truthy rows into an array. Collect permits arbitrary finite lengths including zero.
Every retained element needs a frame through remaining callbacks. A nominal
class invariant suffices. A mutable predicate true at creation alone fails even
on two heaps. This replaces both callback postconditions in VoteDispatch with
smaller API and execution assumptions. VoteTail.readback links to every
applicable decoded overload. Explicit false at Story's initial vote forces nil
under Normal independently of the callback result types. Comment invokes the
recalculation directly after create!.

The six existing auxiliary declarations are independently compared as parsed
method types. The sidecar models local evidence withdrawal under fixed shared
assumptions. It does not propagate product invalidation. Prefix calls whose
results are discarded need no result bound here. Changes to dispatch, control
flow assumptions, Rails contracts or decoder invalidate the affected argument
even with matching hashes. The source pins detect drift only. Ruby extraction,
semantic correspondence, RBS decoding, input admission, visibility, termination,
and rename safety are outside these theorems. No additional coverage counted.

### Independent downstream guards

VoteGuard.readback assumes a fresh domain at the second guard (Story, nil,
Array of Story), and stability from that read to argument capture. It does
not need a missing Array#is_gone?. A passing subhead? test excludes nil and
arrays under standard lookup with no dynamic fallback. A truthy can_flag?
exit requires Story or Comment by its body. Standard kind tests exclude
Comment in this domain. If the fresh domain also includes Comment the latter
argument fails. Earlier sends are not certified by downstream checks.
User, vote, reason admission and execution correspondence remain separate.
The replay compares eight certificates across three sends to extracted
controller and user methods with controlled collaborators. The stability
bit masks evidence, with two additional concrete replacement witnesses.
Only unvote delivers an array under both standard downstream assumptions.
This measures conditional downstream coverage, not additional RBS slots.
