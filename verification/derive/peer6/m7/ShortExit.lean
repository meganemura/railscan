import ExitContract
open Body Terminal ExitContract
namespace ShortExit

def branch (disj : Bool) (l r : Expr) :=
  Expr.node (if disj then "or" else "and") "" [l,r]

-- Only a short-circuiting left value reaches the enclosing result.
theorem join {w : World} {s : State} {p : V → Prop} {disj : Bool}
    (early : Early (eval w n l) s p)
    (stop : ∀ x u, (eval w n l).run s = (.ok x,u) → truthy x = disj → p x)
    (next : ∀ x u, (eval w n l).run s = (.ok x,u) → truthy x ≠ disj → Bound w n r u p) :
    Bound w (n+1) (branch disj l r) s p := by
  intro v t h
  have shape : eval w (n+1) (branch disj l r) =
      (eval w n l >>= fun x => if truthy x == disj then pure x else eval w n r) := by
    cases disj <;> rfl
  have eq := h.1
  unfold run at eq
  rw [shape,step] at eq
  cases hl : (eval w n l).run s with
  | mk a u =>
    rw [hl] at eq
    cases a with
    | error e =>
      cases e with
      | ret x =>
        change (Outcome.normal x,u) = (Outcome.normal v,t) at eq
        cases eq
        exact early _ _ hl
      | _ => cases eq
    | ok x =>
      change outcome ((if truthy x == disj then pure x else eval w n r).run u) = _ at eq
      by_cases test : truthy x = disj
      · rw [ite_eq_left (by simp [test])] at eq
        change (Outcome.normal x,u) = (Outcome.normal v,t) at eq
        cases eq
        exact stop _ _ hl test
      · rw [ite_eq_right (by simpa using test)] at eq
        exact next x u hl test v t ⟨eq,h.2⟩
#print axioms join
end ShortExit

namespace ShortExit
def Returns (w : World) (p : V → Prop) (e : Expr) := ∀ n s, Bound w n e s p

theorem same (left : Returns w p l) (right : Returns w p r) :
    Returns w p (branch disj l r) := by
  intro n s
  cases n with
  | zero => intro v t h; cases h.1
  | succ n =>
    apply join
    · intro v t h
      apply left n s v t
      exact ⟨by unfold run; rw [h],by simp⟩
    · intro v t h _
      apply left n s v t
      exact ⟨by unfold run; rw [h],by simp⟩
    · exact fun _ u _ _ => right n u

def boolean (v : V) := ∃ b, v = .bool b

theorem admin (session : Returns w boolean a) (oauth : Returns w boolean b)
    (adminRole : Returns w boolean c) :
    Returns w boolean (branch true a (branch false b c)) :=
  same session (same oauth adminRole)

theorem shortText (w : World) (s : State) (r : Expr) :
    ¬ Bound w 2 (branch true (.node "str" "x" []) r) s boolean := by
  intro h
  obtain ⟨_,eq⟩ := h (.str "x") s ⟨rfl,by simp⟩
  cases eq
#print axioms admin
#print axioms shortText
end ShortExit
