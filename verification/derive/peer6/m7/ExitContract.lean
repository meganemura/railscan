import TailExit
open Body TailExit
namespace ExitContract
abbrev Bound (w : World) (n : Nat) (e : Expr) (s : State) (p : V → Prop) :=
  ∀ v t, Allows w n e s (.normal v) t → p v

def Early (m : M α) (s : State) (p : V → Prop) :=
  ∀ v t, m.run s = (.error (.ret v),t) → p v

theorem seqBound
    (early : Early (sequence (eval w n) xs) s p)
    (tail : ∀ x u, (sequence (eval w n) xs).run s = (.ok x,u) → Bound w n last u p) :
    Bound w (n+1) (.node "seq" "" (xs ++ [last])) s p := by
  intro v t exit
  rcases lastStep exit with e | ⟨x,u,h,e⟩
  · exact early v t e
  · exact tail x u h v t e

theorem branchBound
    (early : Early (eval w n pred) s p)
    (arms : ∀ x u, (eval w n pred).run s = (.ok x,u) →
      Bound w n (if truthy x then yes else no) u p) :
    Bound w (n+1) (.node "if" "" [pred,yes,no]) s p := by
  intro v t exit
  rcases conditional exit with e | ⟨x,u,h,e⟩
  · exact early v t e
  · exact arms x u h v t e

theorem callBound
    (early : Early (Terminal.inputs w n r args) s p)
    (contract : ∀ recv argv u, (Terminal.inputs w n r args).run s = (.ok (recv,argv),u) →
      ∀ v heap, w.send k recv argv u.heap = some (.ok v,heap) → p v) :
    Bound w (n+2) (Terminal.direct k r args) s p := by
  intro v t exit
  rcases TailExit.call exit with e | ⟨recv,argv,u,h,e⟩
  · exact early v t e
  · exact contract recv argv u h v t.heap e
#print axioms seqBound
#print axioms branchBound
#print axioms callBound
end ExitContract

namespace ExitContract
def nilReturn := Expr.node "return" "" [.node "nil" "" []]

theorem skipped (w : World) (s : State) (last : Expr) :
    Allows w 3 (.node "seq" "" [nilReturn,last]) s (.normal .null) s ∧
    ¬ Bound w 3 (.node "seq" "" [nilReturn,last]) s (fun v => v ≠ .null) := by
  have h : Allows w 3 (.node "seq" "" [nilReturn,last]) s (.normal .null) s :=
    ⟨rfl,by simp⟩
  exact ⟨h,fun b => b _ _ h rfl⟩
#print axioms skipped
end ExitContract
