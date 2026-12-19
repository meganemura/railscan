namespace LoopInput
variable {V : Type}
-- Normal exits only. Each payload predicate is an upper bound at the
-- corresponding break, including all preceding iterations and effects.
inductive Exit (nilVal : V) (mayStop : Bool) (payloads : List (V → Prop)) : V → Prop
  | stop : mayStop = true → Exit nilVal mayStop payloads nilVal
  | brk {p : V → Prop} : p ∈ payloads → p x → Exit nilVal mayStop payloads x
  | again : Exit nilVal mayStop payloads x → Exit nilVal mayStop payloads x

def covers (n : V) (stop : Bool) (ps : List (V → Prop)) (P : V → Prop) :=
  (stop = true → P n) ∧ ∀ p ∈ ps, ∀ x, p x → P x

theorem least : covers n stop ps P ↔ ∀ x, Exit n stop ps x → P x := by
  constructor
  · intro h x r
    induction r with
    | stop e => exact h.1 e
    | brk m e => exact h.2 _ m _ e
    | again _ ih => exact ih
  · intro h
    exact ⟨fun e => h _ (.stop e),fun _ m _ e => h _ (.brk m e)⟩

theorem call {n x y : V} {sites : List (Bool × List (V → Prop))} {site : Bool × List (V → Prop)} {P Q : V → Prop} {body : V → V → Prop} (allSites : ∀ site ∈ sites, covers n site.1 site.2 P)
    (here : site ∈ sites) (r : Exit n site.1 site.2 x)
    (dispatch : ∀ a b, P a → body a b → Q b) (returned : body x y) : P x ∧ Q y := by
  have arg := least.mp (allSites site here) x r
  exact ⟨arg,dispatch x y arg returned⟩

example : ¬ covers (none : Option String) false [fun v => v = some "s"] (· = none) := by
  simp [covers]
#print axioms call
end LoopInput
