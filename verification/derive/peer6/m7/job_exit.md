# Deriving the three rest-frame job results

Use rest_frame.md inputs from the repository root. Choose a fresh
relative output path.

    bash verification/derive/peer6/m7/job_exit.sh tmp/r91/jobclean1

    e9622d5944584e35cff77db4e671ef7aa44d4f908807d977b9b9ba088accc680  plans.json
    7ad0aca52e70a9c4e09196c61f51281c4db615373553782ab1a24dfca8460bde  trial0.rbs

The full source inventory stays at 769 definitions and 1143 slots.
Use zero-based slots 400, 427 and 444 for the three results. No change
to withdrawn 977. In contrast to the earlier rest frame experiment,
the return proposal comes from Lean evaluation of the lowered tails.
The previous ledger supplies comparison values only. Reread all three
polymorphic declarations. No concrete type credit for unread arguments.
No scheduling, network, database, backup or other job execution.

* MastodonSyncListJob returns nil through a bare return, an omitted
  branch or the normal fallthrough of the conditional raise in the
  pinned external add_list_accounts definition.
* ResticJob returns true under the normal exception-enabled system rule.
* WalCheckpointJob forwards the block result of checkpoint, either nil
  or the adapter-specific array of string-keyed integer records.

JobMachine.hidden proves frame erasure for the restricted machine,
including arbitrary effects before the tail. sameOutcomes proves both
directions against JobExit.Normal for results only. normalResult applies
RestFrame.polymorphic without assuming the three old return types.
The static value predicate for rows requires stable payload membership
through forwarding. It does not model arbitrary alias mutation.

Revoke each of six selected bridge premises independently and all at
once. Check exact surviving declarations, including both nested forward
edges of the checkpoint job. The cut list does not cover every ambient
assumption. Rebuild on changes to source, extraction, visibility,
dispatch, private frame access, branch lowering, exceptions, nonlocal
returns, payload stability or RBS interpretation. The fixed AST adapter
is not verified for arbitrary programs. The system rule and SQLite result
shape are explicit API premises. No product or rename claim.

## Mutable result at final observation

JobState.selective checks payload membership at the final state.
At each forwarded result it requires preservation only where the
inner result may contain rows. On these same three plans this gives
zero, zero and two obligations (withShard and checkpoint). Prefix
effects are unrestricted. The two rules for primitive exits still
apply. A checked countermodel keeps the returned handle fixed while
changing its payload in the forwarding step. Ordinary identity and
the earlier static world predicate both hold there. Neither implies
the state-dependent predicate. Treat both obligations as open on
the historical dataset. Withdraw the third declaration via the existing
withShard or checkpoint cut whenever either frame rule is unavailable.

## Discharging the two preservation obligations in a heap model

After running job_exit.sh, use a fresh destination for the optional
adapter control. Requires activerecord 8.1.4.1 and sqlite3 2.10.2.

    d=verification/derive/peer6/m7
    o=tmp/r91/jobclean1
    curl -fsSL https://rubygems.org/gems/solid_cache-1.0.10.gem -o "$o/cache.gem"
    ruby "$d/job_sql.rb" verification/targets/lobsters "$o/cache.gem" "$o/sql.json"

With SQLite 3.54.1, sql.json SHA256
051f3ca8f2b1eca359f1144a781798daebb35c0de50fe4cd30770327e13cf03a.
The cache archive matches the app lock. Check the installed connection
handling file digest separately. Inspect the direct call and connected
branch, including conditional Relation loading and stack pop. The
isolated in-memory test uses connected_to on the writing role with
NOOP and TRUNCATE. Both arrays and their row contents survive the call.
It does not start the application or exercise actual multi-shard routing.

JobCleanup.rowResult obtains both state obligations from the concrete
layout, storage invariant and cleanup transition. Arrays cannot be
relations. The stack slot initially contains metadata, so no cell
required to carry row entries aliases that slot. The modeled array is
an immutable list of references, each row records string/integer pairs.
Aliasing among row references is allowed. Unknown additional cleanup
effects, mutating the array reference vector, changing payload encoding,
or custom callbacks invalidate this application. Source to transition
correspondence and the adapter rule remain open. No activation in product.

## Independent syntax path

The same script now reads the four pinned files with Ripper separately
from the Prism inventory. The Ripper adapter emits a restricted body
for each entry, inlining the two pinned callees. The raw body inventory
SHA256 is 98d3030729fa80db0e027735c7a53e71149c070256358f941523e6a79fc76953.
Reject any change to it until the new body inventory is checked.
JobLower compares owner, index, source identity and complete lowered
plan by structural equality. Three pairs match. Six mutations per pair
are rejected, including loss of a prefix effect and a spurious branch
whose result could already be admitted. Run this gate before emission.

JobLower.finalRows connects normal executions of the restricted body
through the compared plan to membership at the exit heap. A guarded
bare return stops on true, a terminal if falls through on false. Their
overapproximated result plans deliberately forget guard polarity.
Equality of plans therefore does not establish path equivalence.
The lowering theorem is one way. The Ripper adapter, parsing and its
classification of ignored prefixes remain premises. In particular no
claim that two front ends prove Ruby source semantics, or that these
decoders are safe on arbitrary new files.

## Control check before emission

JobPolarity.different gives two bodies with definitionally identical
lowered plans but distinct normal results on a fixed true test. Compare
an additional ordered control encoding, independently generated from
Prism, with the restricted Ripper body. Include whether a guarded return
uses unless. The previous body digest ed637251 no longer applies.
JobPolarity.injective proves equal encodings imply identical restricted
bodies. This covers effect positions, selected send labels and the three
branch forms. Four branch sites give eight rejected substitutions.
The encoding omits predicate expressions, receiver evaluation, exact
effects, block internals and dispatch identity. Preserve both source
digest checks. No argument for rename safety follows from the encoding.

control.json 632fc89a65ccd6c06d008ed4f1021bd357a06e1b4bfd190f62fa3ab14539d2b7

## Decoding final bytes

JobDecode.readDecl recognizes only the three canonical result forms,
three owners and one polymorphic perform layout used by trial0.rbs.
It compares actual strings rather than reusing the producer's spell
function. covered proves no accepted recipe lacks a declaration.
member transfers the checked final-state predicate through the decoded
result of that member. Eight layout, selector, domain and result edits
fail, including a widening. Exact agreement is a provenance check.
Rejecting a wider type does not show that the wider type is unsound.
The Ruby parser independently checks the produced signature as before.
A proof of arbitrary RBS parsing, of the consumer's interpretation,
or of actual source execution does not follow.
