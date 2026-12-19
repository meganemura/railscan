# Unknown normal values and absent exits

    lean verification/derive/peer6/m7/NormalUnion.lean
    ruby verification/derive/peer6/m7/normal_union.rb

For a local or ordinary ivar ||=, classify outcomes as dead (proof of
no normal return), known predicate, or unknown. Unknown absorbs any join.
A known nil is a normal value. The RHS relation is indexed by the previous
value and can overapproximate all possible effects on the result. The
criterion assumes complete coverage and ordinary Ruby truthiness. It makes
no post-state guarantee. Under an arbitrary RHS and reachable falsey
input only a universal return predicate is justified. Retaining a narrower
predicate is valid exactly when all reachable normal RHS returns fit it,
given coverage of kept values. A missing summary never proves dead.

For while, carry an inductive invariant over loop heads. Include nil on
ordinary termination and every reachable break payload for this loop.
Unreachable and raising paths need no normal arm. The transition must
include condition effects and back edges, and exits must already resolve
target scope, ensure and nonlocal transfer. Unknown reachable breaks
prevent nil-only inference. MRI controls show a class after two back
edges and nil on ordinary stop. These are finite probes, not the proof.
No parser, product checker, rename or official measurements here.
