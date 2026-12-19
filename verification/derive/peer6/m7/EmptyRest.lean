import ForwardCore
open ForwardDomain
namespace EmptyRest

def admitsBot (xs : List α) := ∀ x, x ∈ xs → False

theorem empty : admitsBot xs ↔ xs = [] := by
  cases xs with
  | nil => simp [admitsBot]
  | cons x xs =>
    constructor
    · intro h; exact False.elim (h x List.mem_cons_self)
    · intro h; cases h

-- The original Ruby wrapper accepts arbitrary lists at entry. Only the
-- forwarded, normally returning domain is claimed by this declaration.
theorem exactDomain : (admitsBot pos ∧ admitsBot kw) ↔ (pos = [] ∧ kw = []) := by
  rw [empty,empty]

theorem covered {e : Evidence} (ok : valid e = true)
    (hit : t ∈ e.targets) (normal : normalAt sem t pos kw v) :
    (admitsBot pos ∧ admitsBot kw) ∧ BranchCover.admits sem e.result v := by
  obtain ⟨hp,hk,hv⟩ := forward ok hit normal
  exact ⟨exactDomain.mpr ⟨hp,hk⟩,hv⟩

example : ¬ admitsBot [false] := by simp [empty]
#print axioms covered
end EmptyRest
