namespace ViewBuffer
variable {V : Type}

-- The block can mutate the output buffer. Its result is ignored.
inductive Body (V : Type) where
  | normal (ignored current : V)
  | raised (error : V)

def install (arg : Option V) (truthy : V → Bool) (fresh : V) :=
  match arg with
  | some x => if truthy x then x else fresh
  | none => fresh

def finish (old : V) : Body V → Except V V × V
  | .normal _ current => (.ok current,old)
  | .raised e => (.error e,old)

theorem restored (old : V) (b : Body V) : (finish old b).2 = old := by
  cases b <;> rfl

theorem sound {arg : Option V} {fresh old v : V} {truthy : V → Bool}
    {P Buffer : V → Prop} {block : V → Body V}
    (input : ∀ a, arg = some a → P a)
    (created : Buffer fresh)
    (stable : ∀ x ignored current, block x = .normal ignored current →
      current = x ∨ Buffer current)
    (normal : (finish old (block (install arg truthy fresh))).1 = .ok v) :
    P v ∨ Buffer v := by
  cases e : block (install arg truthy fresh) with
  | raised err => rw [e] at normal; contradiction
  | normal ignored current =>
    rw [e] at normal
    cases normal
    rcases stable _ _ _ e with rfl | ok
    · cases arg with
      | none => exact Or.inr created
      | some a =>
        simp only [install]
        split
        · exact Or.inl (input a rfl)
        · exact Or.inr created
    · exact Or.inr ok

example : (finish 0 (.normal 42 9)).1 = Except.ok 9 := rfl
#print axioms sound
#print axioms restored
end ViewBuffer
