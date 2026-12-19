import CompactJson
open DatedDocument CompactJson
namespace RegisterPath

-- The final URI parser decision is deliberately opaque.
def accepts (uri : String → Bool) : Value → Bool
  | .atom (.text s) => decide (s.length ≤ 2000) && uri s
  | _ => false

def rejects (uri : String → Bool) : Value → Bool
  | .array xs => xs.isEmpty || decide (xs.length > 10) || !xs.all (accepts uri)
  | _ => true

theorem textOnly {x uri} (safe : accepts uri x = true) :
    ∃ s, x = .atom (.text s) := by
  unfold accepts at safe
  split at safe
  · exact ⟨_,rfl⟩
  · contradiction

theorem validList {x uri} (h : rejects uri x = false) :
    ∃ xs, x = .array xs ∧ xs ≠ [] ∧ xs.length ≤ 10 ∧
      ∀ v ∈ xs, ∃ s, v = .atom (.text s) := by
  unfold rejects at h
  split at h
  · rename_i xs
    simp only [Bool.or_eq_false_iff, decide_eq_false_iff_not, Bool.not_eq_false',
      List.all_eq_true] at h
    refine ⟨xs,rfl,?_,Nat.le_of_not_gt h.1.2,fun v hv => textOnly (h.2 v hv)⟩
    intro e
    have empty := h.1.1
    rw [e] at empty
    contradiction
  · contradiction

-- Caller obligations exclude skipped validation and swallowed rollback.
structure Created (uri : String → Bool) (atValidation atRender : Value) : Prop where
  noErrors : rejects uri atValidation = false
  stable : atRender = atValidation

theorem rendered {x y uri} (h : Created uri x y) :
    ∃ xs, compact y = some (.array xs) ∧ xs ≠ [] ∧ xs.length ≤ 10 ∧
      (∀ v ∈ xs, ∃ s, v = .atom (.text s)) ∧ InDomain false (.array xs) := by
  obtain ⟨xs,eq,ne,len,items⟩ := validList h.noErrors
  rw [h.stable,eq]
  refine ⟨xs,rfl,ne,len,items,.array ?_⟩
  intro v hv
  obtain ⟨s,rfl⟩ := items v hv
  exact .atom

example : rejects (fun _ => true) (.array [.atom (.text "a")]) = false ∧
    compact (.atom .nil) = none := ⟨rfl,rfl⟩
#print axioms rendered
end RegisterPath
