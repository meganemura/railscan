import Std
namespace Moving
theorem upper {P : α → Prop} (tail : ∀ x ∈ xs, P x) :
    ∀ x ∈ receiver :: xs, x = receiver ∨ P x := by
  intro x hx
  exact (List.mem_cons.mp hx).imp_right (tail x)

theorem narrow {P : α → Prop} :
    (∀ x ∈ receiver :: xs, P x) ↔ P receiver ∧ ∀ x ∈ xs, P x := by
  simp

example : ¬ ∀ x ∈ [false,true], x = true := by decide
#print axioms upper
#print axioms narrow
end Moving
