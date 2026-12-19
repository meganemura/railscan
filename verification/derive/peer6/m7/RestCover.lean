import KeywordBound
import BranchCover
open Body KeywordBound BranchCover
namespace RestCover

-- Witnesses describe the keyword-rest fragments after excluding named
-- parameters. The Ruby binder and source coverage are separate obligations.
inductive Fragment (c : Certificate) (sem : String → V → Prop) : List V → Prop where
  | empty : Fragment c sem []
  | pair : arm ∈ c.paths → admits sem arm v → Fragment c sem xs →
      Fragment c sem (k :: v :: xs)

theorem fragment {c : Certificate} {sem : String → V → Prop}
    (ok : check c = true) (h : Fragment c sem xs) :
    Fits (admits sem c.result) xs := by
  induction h with
  | empty => exact .empty
  | pair member normal _ ih => exact .pair (covered sem ok member normal) ih

theorem folded {c : Certificate} {sem : String → V → Prop}
    (ok : exactJoin c = true) (parts : List (List V))
    (all : ∀ part ∈ parts, Fragment c sem part)
    (start : Fits (admits sem c.result) initial)
    (done : parts.foldlM mergePairs initial = some final) :
    Fits (admits sem c.result) final := by
  induction parts generalizing initial with
  | nil => cases done; exact start
  | cons x xs ih =>
    have next := fragment (Bool.and_eq_true_iff.mp ok).1 (all x (by simp))
    cases eq : mergePairs initial x with
    | none => simp [List.foldlM,eq] at done
    | some mid =>
      apply ih (fun y mem => all y (List.mem_cons_of_mem _ mem)) (merge next start eq)
      simpa [List.foldlM,eq] using done

#print axioms folded
end RestCover

namespace RestCover
-- Instantiate with the five alternatives reread from the emitted ** parameter.
def metadata : Certificate :=
  let types := ["::Array[::Integer | ::String]", "::Array[::String]", "::Integer", "::String", "nil"]
  ⟨types.map (fun t => [t]), types⟩

theorem metadataBound {sem : String → V → Prop} (parts : List (List V))
    (all : ∀ part ∈ parts, Fragment metadata sem part)
    (done : parts.foldlM mergePairs [] = some final) :
    Fits (admits sem metadata.result) final :=
  folded (by decide : exactJoin metadata = true) parts all .empty done

#print axioms metadataBound
end RestCover

#eval (Lean.toJson (RestCover.metadata.paths, RestCover.metadata.result)).compress
