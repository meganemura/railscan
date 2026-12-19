import DatedDocument
open DatedDocument
namespace CompactJson

def compact : Value → Option Value
  | .atom .nil => none
  | v => some v

theorem optional {x} (h : InDomain false x) :
    ∀ v, compact x = some v → InDomain false v := by
  intro v hv
  unfold compact at hv
  split at hv
  · cases hv
  · cases hv; exact h

theorem required {x} (h : InDomain false x) (registered : x ≠ .atom .nil) :
    ∃ v, compact x = some v ∧ InDomain false v := by
  refine ⟨x,?_,h⟩
  unfold compact
  split
  · contradiction
  · rfl

example : InDomain false (.atom .nil) ∧ compact (.atom .nil) = none := ⟨.atom,rfl⟩
example : compact (.atom (.flag false)) = some (.atom (.flag false)) := rfl
#print axioms required
#print axioms optional
end CompactJson
