# Association-dependent bodies

After poly.sh in association.md:

    d=verification/derive/peer6/m7
    o=tmp/r91/final.we90Mw
    bash "$d/assoc_chain.sh" "$o"
    ruby "$d/assoc_overlap.rb" "$o" tmp/r75/replay

    05ab40b913cf19acb8f31cf61ed73327ae9e8635d99cccaab4dc19c27268eb9f  assoc_chain_sources.json
    fa80127711f5c59d743fff2ba6e895c51712f479a380e2a4956be4d017ee3258  assoc_chain0.rbs

Eight source methods, eleven slots. The independent projection grows
from 772 to 780 members excluding two auxiliary members. Comparing this
delta alone after withdrawing 977, saved moves 441 to 444 (324 full,
4 partial, 441 missing), querychecked stays 1131 (757 full, 10 partial,
2 missing). No new coverage claim against the later snapshot.

Lean checks normal return containment for a hand-lowered expression tree.
The source hash, byte range and owner are pinned. The translation and
leaf contracts remain assumptions. In particular, Story#topic and
Tag#category must resolve to their generated methods, Topic#headline
must reach the generated reader through super, comparisons and present?
must yield booleans, nil must not implement the strict sends, and
interpolation must return String. Category.find_by returns Category or
nil and the assignment expression returns its RHS. The two input profiles
are sufficient domains, not observed call closure. Tap and ensure may
mutate state but cannot replace the normal result. Nonlocal exits and
intercepted raises require separate evidence. The nine single-leaf cuts
test local return dependencies only, not all effects or safe renaming.

The isolated probe evaluates only the pinned definitions. A preexisting
different inverse target survives ||=. An exceptional save runs cleanup.
Direct category_name= returns Category or nil while assignment syntax
returns the input string. The comparison script reads old types only
after emission. Parent names and RBS decoding still require independent
validation against a booted app.

## Independent structural replay
The same script verifies a second path. Ripper parses the exact definition
slices and a restricted recognizer reconstructs Raw trees. Lean compares
their lowering with all eight reference expressions, then independently
recomputes and compares the eight result types. Five structural changes
are rejected (safe navigation, tap, saved local, finder, nested send).
These are input checks, not a Ruby parser correctness proof.

AssocLower.simulate proves forward simulation of every normal Raw run
with arbitrary state transitions into the expression model. resultBound
requires the leaf contract in every reachable call state (the theorem
uses all states). A normal assignment returns its RHS. A normal tap
returns its original receiver. A saved local must survive cleanup. The
first strict read in the interpolation is required, while the remaining
work is summarized by normal string construction. Reads at two sites
need not yield the same value. Deliberately omitted are guard effects
before the chosen arm, actual primitive dispatch, exceptional transfers,
and mutations of captured locals. The front end must justify these
summaries. Output files are consumable only after the whole script passes.

    c8112306bc29acf415a9efae20d6d78f7f793ec4512a98f2e4faa18b99ea2461  assoc_raw.json
    df5c3ca184a4750bc3dd40ecf424abe6c49f49d6130a6d1baca85f204ad9b746  assoc_recomputed.json

## Kernel replay
AssocBytes.file relates an accepted suffix to the ordered slot list with
a normal result theorem per declaration, including exact owner and input
spelling. Only the specified canonical grammar is recognized. A first
splitOn-based parser ran but did not reduce under decide. Exact matching
against finite result spellings permits kernel reduction without native
evaluation. AssocWitness.lean is regenerated and compared byte for byte.
Seven malformed signature changes fail the executable check.

For independent replay without Ruby or the Lobsters checkout:

    d=verification/derive/peer6/m7
    o=$(mktemp -d)
    for m in AssocChain AssocLower AssocBytes; do
      sed '/^def main /,$d' "$d/$m.lean" >"$o/$m.lean"
      (cd "$o"; LEAN_PATH=. lean -o "$m.olean" "$m.lean") || exit 1
    done
    LEAN_PATH="$o" lean "$d/AssocWitness.lean"

    f6490f7f12709a4e307f2f2a60f16e7cf5fd2fde8e25d544da5cae0ad8a6a90c  AssocWitness.lean

The witness contains the eight body trees and the exact lines of the
appended declarations. The certificate assumes the normal Raw semantics,
input profiles and leaf contracts, with no guarantee of termination.
File IO, correspondence to the pinned application, parsing beyond this
grammar and the existing prefix are outside this theorem.

## Origin reconciliation
The final script also emits assoc_manifest.json (SHA256
e190ea3ff2b95f848720207b14e449539a7c95a5a588ec86d21ea864a9742c99).
It maps the 782 parsed members including both auxiliary members to
nine fragments, with fragment hashes. The two origins for
Comment#hat_previously_changed? agree. AssocOrigin checks all 512
availability masks and proves monotonicity and the condition for total
loss. These masks concern provenance only. Validity must already include
the transitive premises of each source. For example losing the generated
Comment association binding invalidates both paths. Origin counts are
neither independent proof counts nor permission to retain stale types.
