namespace NullableDelegate

variable {V : Type}
-- None is a missing receiver. A present receiver may itself return nil.
inductive Normal (read : V → Option String → Prop) :
    Option V → Option String → Prop where
  | present : read u v → Normal read (some u) v

theorem exactBound (read : V → Option String → Prop) (P : Option String → Prop) :
    (∀ receiver v, Normal read receiver v → P v) ↔
    (∀ u v, read u v → P v) := by
  constructor
  · exact fun h u v ok => h _ _ (.present ok)
  · intro h r v n
    cases n with
    | present ok => exact h _ _ ok

theorem absent (read : V → Option String → Prop) : ¬Normal read none v := by
  intro h
  cases h

theorem nullable (read : V → Option String → Prop) (h : read u none) :
    ¬(∀ r v, Normal read r v → v ≠ none) := by
  intro all
  exact all _ _ (.present h) rfl

#print axioms exactBound
#print axioms absent
#print axioms nullable
end NullableDelegate
