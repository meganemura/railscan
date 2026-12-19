/-
A certificate for a closed subset of union equations. No finiteness or
acyclicity of the dependency graph is assumed. The completeness of the
input relation is a premise of its use for a Ruby program.
-/
namespace FormalOrigins

variable {Slot Value : Type}
variable (seed : Slot → Value → Prop) (depends : Slot → Slot → Prop)

inductive Reaches : Slot → Value → Prop where
  | source {s v} : seed s v → Reaches s v
  | forward {s t v} : depends s t → Reaches t v → Reaches s v

structure Check (domain : Slot → Prop) (claim : Slot → Value → Prop)
    (rank : Slot → Value → Nat) : Prop where
  dependencies : ∀ s t, domain s → depends s t → domain t
  sources : ∀ s v, domain s → seed s v → claim s v
  transfers : ∀ s t v, domain s → depends s t → claim t v → claim s v
  support : ∀ s v, domain s → claim s v →
    seed s v ∨ ∃ t, depends s t ∧ claim t v ∧ rank t v < rank s v

variable {seed depends} {domain : Slot → Prop}
variable {claim : Slot → Value → Prop} {rank : Slot → Value → Nat}

theorem exact_origin (h : Check seed depends domain claim rank)
    {s : Slot} {v : Value} (inside : domain s) :
    claim s v ↔ Reaches seed depends s v := by
  constructor
  · intro claimed
    generalize bound : rank s v = n
    induction n using Nat.strongRecOn generalizing s with
    | ind n ih =>
      rcases h.support s v inside claimed with source | ⟨t, edge, previous, smaller⟩
      · exact .source source
      · rw [bound] at smaller
        exact .forward edge (ih _ smaller (h.dependencies s t inside edge) previous rfl)
  · intro reached
    induction reached with
    | source fact => exact h.sources _ _ inside fact
    | forward edge _ ih =>
      exact h.transfers _ _ _ inside edge (ih (h.dependencies _ _ inside edge))

#print axioms exact_origin
end FormalOrigins
