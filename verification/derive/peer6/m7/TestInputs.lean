namespace TestInputs
inductive V where
  | text (str : String)
  | null
  | sym (name : String)
  | withField (v : V)
  | other

def opt (v : V) := v = .null ∨ ∃ s, v = .text s
inductive Configure : V → V → Prop where
  | defaults : Configure (.text url) (.text secret)
  | one : opt u → Configure u (.text secret)
  | two : opt u → opt s → Configure u s
  | restore : opt u → opt s → Configure u s

-- Ruby assignment evaluates to the RHS even if the writer returns something else.
inductive Exit : V → V → V → V → Prop where
  | assign : Configure url secret → Exit url secret writerResult secret

theorem config (h : Exit u s w v) : opt u ∧ opt s ∧ opt v := by
  cases h with
  | assign call =>
    cases call with
    | defaults => exact ⟨.inr ⟨_,rfl⟩,.inr ⟨_,rfl⟩,.inr ⟨_,rfl⟩⟩
    | one x => exact ⟨x,.inr ⟨_,rfl⟩,.inr ⟨_,rfl⟩⟩
    | two x y | restore x y => exact ⟨x,y,y⟩

-- Adapter for a trailing with: keyword at a positional-only Ruby method.
def positional (name content : String) : List V := [.text name,.withField (.text content)]
theorem editor (h : positional name content = [a,b]) :
    (∃ n, a = .text n) ∧ (∃ c, b = .withField (.text c)) := by
  simp [positional] at h
  exact ⟨⟨_,h.1.symm⟩,⟨_,h.2.symm⟩⟩
#print axioms config
#print axioms editor
end TestInputs
