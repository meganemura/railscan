namespace StorageEntry
variable {V S : Type}
-- First call after a presence test; subsequent calls via variant attachment.
inductive Enter (load : S → V → Prop) (present : V → Prop)
    (child : S → V → S → V → Prop) : S → V → Prop where
  | root : load s v → present v → Enter load present child s v
  | recur : Enter load present child s v → child s v t w → Enter load present child t w

theorem inputs {load : S → V → Prop} {present blob : V → Prop}
    {child : S → V → S → V → Prop} {null : V}
    (dispatch : ∀ s v, load s v → blob v ∨ v = null)
    (absent : ¬ present null)
    (association : ∀ s v t w, blob v → child s v t w → blob w)
    {s v} (h : Enter load present child s v) : blob v := by
  induction h with
  | root l p =>
    rcases dispatch _ _ l with b | e
    · exact b
    · exact False.elim (absent (e ▸ p))
  | recur _ edge ih => exact association _ _ _ _ ih edge

-- Safe navigation over an already selected alternative.
inductive Navigate (null : V) (get : S → V → S → V → Prop) : S → V → S → V → Prop where
  | skip : Navigate null get s null s null
  | send : v ≠ null → get s v t w → Navigate null get s v t w

theorem reader {get : S → V → S → V → Prop} {null v w : V} {s t : S}
    {credential user : V → Prop} (lookup : credential v ∨ v = null)
    (assoc : ∀ a x b y, credential x → get a x b y → user y ∨ y = null)
    (h : Navigate null get s v t w) : user w ∨ w = null := by
  cases h with
  | skip => exact .inr rfl
  | send n g => exact assoc _ _ _ _ (lookup.resolve_right n) g
#print axioms inputs
#print axioms reader
end StorageEntry
