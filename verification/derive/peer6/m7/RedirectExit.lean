namespace RedirectExit
variable {V : Type}
inductive Normal (str : V → Prop) (null x : V) : V → Prop where
  | host : str h → Normal str null x h
  | missing : Normal str null x null
  | custom : Normal str null x x

theorem poly {input str convertible : V → Prop} (bound : ∀ z, input z → convertible z)
    (arg : input x) (run : Normal str null x y) :
    convertible x ∧ (input y ∨ str y ∨ y = null) := by
  refine ⟨bound _ arg, ?_⟩
  cases run with
  | host h => exact .inr (.inl h)
  | missing => exact .inr (.inr rfl)
  | custom => exact .inl arg

theorem registered {str : V → Prop} (valid : str x) (run : Normal str null x y) :
    str y ∨ y = null := by
  have h := (poly (fun _ p => p) valid run).2
  exact h.elim Or.inl id
#print axioms poly
#print axioms registered
end RedirectExit
