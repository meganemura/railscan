namespace MarkdownLookup
variable {V : Type}
-- Closed inventory of associations whose reflected class equals Markdown.
inductive Lookup (recognized : String → Prop) (send : String → V → Prop)
    (nilVal : V) : String → V → Prop where
  | miss : ¬ recognized name → Lookup recognized send nilVal name nilVal
  | hit : recognized name → send name v → Lookup recognized send nilVal name v

theorem lookup {recognized : String → Prop} {send : String → V → Prop}
    {p : V → Prop} (inventory : ∀ k, recognized k → k = "body")
    (getter : ∀ x, send "body" x → p x)
    (run : Lookup recognized send nilVal name v) : p v ∨ v = nilVal := by
  cases run with
  | miss => exact .inr rfl
  | hit h call =>
    rw [inventory _ h] at call
    exact .inl (getter _ call)

example : Lookup (fun _ => True) (fun k n => k = "other" ∧ n = 2) 0 "other" 2 ∧
    ¬ (2 = 1 ∨ 2 = (0 : Nat)) := by
  exact ⟨.hit trivial ⟨rfl,rfl⟩, by decide⟩
#print axioms lookup
end MarkdownLookup
