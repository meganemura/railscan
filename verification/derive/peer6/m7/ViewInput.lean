import ScopeCore
open Body Terminal ScopeCalls Correlated
namespace ViewInput

-- Presence is receiver-valued. A membership test must also establish
-- literal equality of the returned receiver, not just a truthy comparison.
def Member (options : List String) (v : V) :=
  ∃ x ∈ options, v = .str x

theorem defaulted (normal : ∀ d u x z, (eval w d lhs).run u = (.ok x,z) →
      Member options x ∨ x = .null)
    (allowed : fallback ∈ options)
    (ok : (eval w n (.node "or" "" [lhs,.node "str" fallback []])).run s = (.ok v,t)) :
    Member options v := by
  cases n with
  | zero => cases ok
  | succ d =>
    rw [eval] at ok
    obtain ⟨x,u,h,last⟩ := splitOk ok
    rcases normal _ _ _ _ h with ⟨a,ha,rfl⟩|rfl
    · cases last
      exact ⟨a,ha,rfl⟩
    · cases d <;> cases last
      exact ⟨fallback,allowed,rfl⟩

-- A relation between issued payloads and decoded values, not a cryptographic claim.
inductive Payload (url : V → Prop) (roundtrip : V → V → Prop) : V → Prop
  | direct : url x → Payload url roundtrip x
  | recovered : Payload url roundtrip x → roundtrip x y → Payload url roundtrip y

theorem reader (source : ∀ x, url x → IsText x)
    (codec : ∀ x y, roundtrip x y → IsText x → IsText y)
    (origin : Payload url roundtrip v) : IsText v := by
  induction origin with
  | direct h => exact source _ h
  | recovered _ h ih => exact codec _ _ h ih

theorem otherIssuer :
    Payload (fun v => v = .null) Eq .null ∧ ¬ IsText .null := by
  exact ⟨.direct rfl,by simp [IsText]⟩
#print axioms defaulted
#print axioms reader
#print axioms otherIssuer
end ViewInput
