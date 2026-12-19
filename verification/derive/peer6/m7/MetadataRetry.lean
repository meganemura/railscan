import Std
namespace MetadataRetry
inductive Result (β : Type) where
  | returned (value : β)
  | raised
  | exhausted

-- Each retryable failure compares the current item with the original last.
-- The failure schedule may differ even at equal addresses.
def run [DecidableEq α] (last : α) : List (α × Except Bool β) → Result β
  | [] => .exhausted
  | (_, .ok y) :: _ => .returned y
  | (_, .error false) :: _ => .raised
  | (x, .error true) :: tail => if x = last then .raised else run last tail

theorem noFallthrough [DecidableEq α] {xs : List (α × Except Bool β)}
    (lastIn : last ∈ xs.map Prod.fst) : run last xs ≠ .exhausted := by
  induction xs with
  | nil => simp at lastIn
  | cons a xs ih =>
    obtain ⟨x,r⟩ := a
    cases r with
    | ok => simp [run]
    | error retry =>
      cases retry
      · simp [run]
      · simp only [run]
        split
        · simp
        · rename_i ne
          apply ih
          exact (List.mem_cons.mp lastIn).resolve_left (Ne.symm ne)

theorem normal [DecidableEq α] {xs : List (α × Except Bool β)} {P : β → Prop}
    (ok : ∀ x y, (x, Except.ok y) ∈ xs → P y)
    (h : run last xs = .returned y) : P y := by
  induction xs with
  | nil => cases h
  | cons a xs ih =>
    obtain ⟨x,r⟩ := a
    cases r with
    | ok v => cases h; exact ok x y (by simp)
    | error retry =>
      cases retry
      · cases h
      · simp only [run] at h
        split at h
        · cases h
        · exact ih (fun i j m => ok i j (List.mem_cons_of_mem _ m)) h

example : run (β:=String) 2 [(1,.error true)] = .exhausted := rfl
#print axioms noFallthrough
#print axioms normal
end MetadataRetry
