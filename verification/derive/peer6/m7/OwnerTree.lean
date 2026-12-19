import Body
open Body
namespace OwnerTree

def live : V → Bool
  | .null => false
  | _ => true

def compact (xs : List V) := xs.filter live

-- A finite derivation records concatenation by flat_map. Only recursive
-- calls supply arrays. A scalar result must not have a to_ary conversion.
inductive Expansion (book : V → Prop) : List V → Prop where
  | empty : Expansion book []
  | direct : book v → Expansion book [v]
  | lookup : (v = .null ∨ book v) → Expansion book [v]
  | variant : Expansion book inner → Expansion book (compact inner)
  | append : Expansion book xs → Expansion book ys → Expansion book (xs ++ ys)

theorem raw (trace : Expansion book xs) :
    ∀ v ∈ xs, v = .null ∨ book v := by
  induction trace with
  | empty => simp
  | direct h => simpa using (Or.inr h : _ = V.null ∨ book _)
  | lookup h => simpa using h
  | variant _ ih =>
    intro v h
    exact ih v (List.mem_filter.mp h).1
  | append _ _ left right =>
    intro v h
    exact (List.mem_append.mp h).elim (left v) (right v)

theorem result (trace : Expansion book xs) :
    ∀ v ∈ compact xs, book v := by
  intro v mem
  obtain ⟨h,keep⟩ := List.mem_filter.mp mem
  rcases raw trace v h with rfl|ok
  · cases keep
  · exact ok

theorem falseSurvives : V.bool false ∈ compact [.null,.bool false] := by
  simp [compact,live]

#print axioms result
#print axioms falseSurvives
end OwnerTree
