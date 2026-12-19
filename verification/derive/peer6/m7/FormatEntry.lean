namespace FormatEntry
variable {V S : Type}
inductive Call (str : V → Prop) (nilVal : V) : V → Prop where
  | persisted : str x → Call str nilVal x
  | guarded : (str x ∨ x = nilVal) → x ≠ nilVal → Call str nilVal x

theorem domain (h : Call str nilVal v) : str v := by
  cases h with
  | persisted ok => exact ok
  | guarded h n => exact h.resolve_right n

-- Slice result types are independent. Interpolation consumes both normal results.
inductive Format (pack : String → V) (slice : V → Nat → Nat → S → V → S → Prop)
    (render : V → S → String → S → Prop) : V → S → V → S → Prop where
  | normal : slice x 0 3 s a t → render a t p u →
      slice x 4 7 u b v → render b v q w →
      Format pack slice render x s (pack (p ++ "-" ++ q)) w
theorem output {pack : String → V} {str : V → Prop}
    {slice : V → Nat → Nat → S → V → S → Prop} {render : V → S → String → S → Prop}
    (ok : ∀ text, str (pack text)) (h : Format pack slice render x s y t) : str y := by
  cases h
  exact ok _
#print axioms domain
#print axioms output
end FormatEntry
