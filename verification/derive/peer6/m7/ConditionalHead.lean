import ExitContract
open Body ExitContract
namespace ConditionalHead

def allowed (v : V) := v = .bool true ∨ v = .null
def empty := Expr.node "nil" "" []

theorem nilExit (w : World) (n : Nat) (s : State) : Bound w n empty s allowed := by
  intro v t h
  cases n with
  | zero => cases h.1
  | succ =>
    have eq := h.1
    change (Outcome.normal V.null,s) = (Outcome.normal v,t) at eq
    cases eq
    exact .inr rfl

def guarded (positive : Bool) (test send : Expr) :=
  if positive then Expr.node "if" "" [test,send,empty]
  else Expr.node "if" "" [test,empty,send]

theorem sound {w : World} {positive : Bool}
    (early : Early (eval w n pred) s allowed)
    (called : ∀ x u, (eval w n pred).run s = (.ok x,u) →
      truthy x = positive → Bound w n send u allowed) :
    Bound w (n+1) (guarded positive pred send) s allowed := by
  cases positive <;> apply branchBound early <;> intro x u ok <;>
    cases eq : truthy x <;> simp <;>
    first | exact nilExit w n u | exact called x u ok eq

theorem prefixed (prefixOK : Early (TailExit.sequence (eval w (n+1)) xs) s allowed)
    (testOK : ∀ y u, (TailExit.sequence (eval w (n+1)) xs).run s = (.ok y,u) →
      Early (eval w n pred) u allowed)
    (sendOK : ∀ y u, (TailExit.sequence (eval w (n+1)) xs).run s = (.ok y,u) →
      ∀ x z, (eval w n pred).run u = (.ok x,z) → truthy x = positive →
        Bound w n send z allowed) :
    Bound w (n+2) (.node "seq" "" (xs ++ [guarded positive pred send])) s allowed :=
  seqBound prefixOK fun y u h => sound (testOK y u h) (sendOK y u h)

#print axioms sound
#print axioms prefixed
end ConditionalHead

namespace FactoryReturn
-- Membership is stable under the modeled heap changes; allocation freshness is unnecessary.
theorem instanceBound {w : World} {member : Nat → Prop} {klass : V}
    (receiver : ∀ recv argv u, (Terminal.inputs w n r args).run s = (.ok (recv,argv),u) →
      recv = klass)
    (ordinary : ∀ argv heap v heap', w.send "new" klass argv heap = some (.ok v,heap') →
      ∃ i, v = .obj i ∧ member i)
    (noEscape : ∀ v t, (Terminal.inputs w n r args).run s ≠ (.error (.ret v),t)) :
    Bound w (n+2) (Terminal.direct "new" r args) s (fun v => ∃ i, v = .obj i ∧ member i) := by
  apply callBound
  · exact fun v t h => False.elim (noEscape v t h)
  · intro recv argv u h v heap e
    rw [receiver recv argv u h] at e
    exact ordinary argv u.heap v heap e
#print axioms instanceBound
end FactoryReturn
