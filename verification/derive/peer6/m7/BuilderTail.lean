import ExitContract
open Body TailExit ExitContract
namespace BuilderTail

-- The list is in actual injection order. Each relation includes effects
-- of constructing one middleware, including the tap and optional freeze.
inductive Chain : List (V → V → Prop) → V → V → Prop where
  | empty : Chain [] v v
  | wrap : f x y → Chain fs y z → Chain (f::fs) x z

def Preserves (p : V → Prop) (f : V → V → Prop) :=
  ∀ x y, p x → f x y → p y

theorem fold {p : V → Prop} (h : Chain fs x y) (base : p x)
    (steps : ∀ f ∈ fs, Preserves p f) : p y := by
  induction h with
  | empty => exact base
  | wrap step _ ih =>
    simp only [List.forall_mem_cons] at steps
    exact ih (steps.1 _ _ base step) steps.2

theorem localBound {p : V → Prop} (base : p seed)
    (steps : ∀ f ∈ fs, Preserves p f)
    (early : Early (sequence (eval w (n+1)) xs) s p)
    (link : ∀ x t, (sequence (eval w (n+1)) xs).run s = (.ok x,t) →
      Chain fs seed (Body.read t.locals "app")) :
    Bound w (n+2) (.node "seq" "" (xs ++ [.node "get" "app" []])) s p := by
  intro v t h
  rcases localExit h with e | ⟨⟨x,hx⟩,eq⟩
  · exact early _ _ e
  · rw [← eq]
    exact fold (link x t hx) base steps

theorem nilTail (early : Early (sequence (eval w n) xs) s (fun v => v = .null)) :
    Bound w (n+1) (.node "seq" "" (xs ++ [.node "nil" "" []])) s (fun v => v = .null) := by
  apply seqBound early
  intro x u _ v t h
  have r := h.1
  cases n with
  | zero => cases r
  | succ =>
    change (Outcome.normal V.null,u) = (Outcome.normal v,t) at r
    cases r
    rfl

example : Chain [fun _ v => v = .obj 2] (.obj 1) (.obj 2) ∧
    (V.obj 2 ≠ V.obj 1) := ⟨.wrap rfl .empty,by simp⟩
#print axioms localBound
#print axioms nilTail
end BuilderTail
