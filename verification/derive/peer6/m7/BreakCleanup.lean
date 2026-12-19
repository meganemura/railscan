import BreakOrigin
open BreakOrigin
namespace BreakCleanup
variable {V K : Type}

-- Only fallthrough keeps the pending event. This restricted stack
-- models replacement jumps, not arbitrary return or exception events.
def unwind (pending : Outcome V) : List (Option (Outcome V)) → Outcome V
  | [] => pending
  | none :: rest => unwind pending rest
  | some replacement :: rest => unwind replacement rest

theorem safe {has : V → K → Prop} {base : List K} {jumps : Nat → List K}
    (prior : valid has base jumps pending)
    (clean : ∀ e, some e ∈ stack → valid has base jumps e) :
    valid has base jumps (unwind pending stack) := by
  induction stack generalizing pending with
  | nil => exact prior
  | cons x xs ih =>
    cases x with
    | none => exact ih prior (fun e h => clean e (.tail _ h))
    | some y => exact ih (clean y (.head _)) (fun e h => clean e (.tail _ h))

theorem caught {target : Nat} {has : V → K → Prop} {base : List K} {jumps : Nat → List K}
    (prior : valid has base jumps pending)
    (clean : ∀ e, some e ∈ stack → valid has base jumps e)
    (ok : deliver target (unwind pending stack) = some v) :
    covered has (base ++ jumps target) v :=
  merge (safe prior clean) ok
#print axioms caught
end BreakCleanup
