import LookupCore
open Body Metadata
namespace Shared

-- A concern can return the receiver even when its nominal client class
-- is not available while checking the module.
theorem refresh {client : V → Prop} (lookup : ∀ x, byId x → client x)
    (run : Refresh receiver byId v) :
    v = receiver ∨ client v ∨ v = .null := by
  cases run with
  | cached | invalid => exact .inr (.inr rfl)
  | updated => exact .inl rfl
  | duplicate h => exact .inr (.inl (lookup _ h))

theorem insufficient : Refresh (.obj 1) (fun _ => False) (.obj 1) ∧
    ¬ ((V.obj 1 = .obj 2) ∨ (V.obj 1 = .null)) := by
  exact ⟨.updated,by simp⟩

-- Predicates with an implicit nil else and an explicit false rescue.
inductive Guarded (accepted : Bool) (test : V → Prop) : V → Prop
  | skip : accepted = false → Guarded accepted test .null
  | invalid : Guarded accepted test (.bool false)
  | tested : accepted = true → test x → Guarded accepted test x

theorem optional (predOK : ∀ x, test x → ∃ b, x = V.bool b)
    (run : Guarded accepted test v) : v = .null ∨ ∃ b, v = .bool b := by
  cases run with
  | skip => exact .inl rfl
  | invalid => exact .inr ⟨false,rfl⟩
  | tested _ h => exact .inr (predOK _ h)

theorem noBoolean : Guarded false (fun _ => False) .null ∧
    ¬ (∃ b, V.null = .bool b) := ⟨.skip rfl,by simp⟩
#print axioms refresh
#print axioms optional
#print axioms noBoolean
end Shared
