import Body
open Body
namespace Exit
inductive Stop where
  | exhausted
  | carried (v : V)
def result : Stop → V
  | .exhausted => .null
  | .carried v => v
theorem coverage (P : V → Prop) (allowed : Stop → Prop) :
    (∀ s, allowed s → P (result s)) ↔
    (allowed .exhausted → P .null) ∧ (∀ v, allowed (.carried v) → P v) := by
  constructor
  · intro h
    exact ⟨h .exhausted, fun v => h (.carried v)⟩
  · rintro ⟨done,br⟩ s hs
    cases s with
    | exhausted => exact done hs
    | carried v => exact br v hs
theorem through (f : V → V) (same : ∀ x, f x = x) (v : V) :
    f (result (.carried v)) = v := same v

def memo (v : V) : V := if truthy v then v else .num 3
theorem intMemo (v : V) (ok : v = .null ∨ ∃ i, v = .num i) :
    ∃ j, memo v = .num j := by
  rcases ok with rfl | ⟨i,rfl⟩
  · exact ⟨3,rfl⟩
  · exact ⟨i,rfl⟩
#print axioms coverage
#print axioms through
#print axioms intMemo
end Exit
