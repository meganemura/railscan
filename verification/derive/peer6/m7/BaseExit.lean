import ExitContract
open Body ExitContract
namespace BaseExit
variable {guard : Expr}

def redirect (v : V) := ∃ i, v = .num i
def rendered (v : V) := ∃ s, v = .str s
def headOK (v : V) := v = .bool true

-- Exits of the guard itself are not covered by either arm.
theorem branches {w : World} {p q : V → Prop}
    (early : Early (eval w n guard) s (fun _ => False))
    (yes : ∀ x u, (eval w n guard).run s = (.ok x,u) → truthy x = true →
      Bound w n l u p)
    (no : ∀ x u, (eval w n guard).run s = (.ok x,u) → truthy x = false →
      Bound w n r u q) :
    Bound w (n+1) (.node "if" "" [guard,l,r]) s (fun v => p v ∨ q v) := by
  apply branchBound
  · exact fun v t h => False.elim (early v t h)
  intro x u h v t exit
  cases b : truthy x with
  | true =>
    simp only [b,ite_true] at exit
    exact .inl (yes x u h b v t exit)
  | false =>
    simp only [b, Bool.false_eq_true, ite_false] at exit
    exact .inr (no x u h b v t exit)

theorem request {w : World}
    (early : Early (eval w n guard) s (fun _ => False))
    (token : ∀ x u, (eval w n guard).run s = (.ok x,u) → truthy x = true →
      Bound w n l u headOK)
    (login : ∀ x u, (eval w n guard).run s = (.ok x,u) → truthy x = false →
      Bound w n r u redirect) :
    Bound w (n+1) (.node "if" "" [guard,l,r]) s (fun v => headOK v ∨ redirect v) :=
  branches early token login

theorem refusal {w : World}
    (early : Early (eval w n guard) s (fun _ => False))
    (verified : ∀ x u, (eval w n guard).run s = (.ok x,u) → truthy x = true →
      Bound w n l u redirect)
    (other : ∀ x u, (eval w n guard).run s = (.ok x,u) → truthy x = false →
      Bound w n r u rendered) :
    Bound w (n+1) (.node "if" "" [guard,l,r]) s (fun v => redirect v ∨ rendered v) :=
  branches early verified other

theorem guardReturn (w : World) (s : State) (l r : Expr) :
    ¬ Bound w 3 (.node "if" "" [nilReturn,l,r]) s (fun v => headOK v ∨ redirect v) := by
  intro claim
  have bad := claim .null s ⟨rfl,by simp⟩
  simp [headOK,redirect] at bad

#print axioms request
#print axioms refusal
#print axioms guardReturn
end BaseExit
