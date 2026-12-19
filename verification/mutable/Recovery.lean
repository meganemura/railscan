import Mutation

namespace Mutable
open Observer Sigfactory

theorem popPrefix (a : List Tag) (k : Nat) :
    applyEdit a (.pop k) = a.take (a.length - k) := by
  have h : a.length ≤ a.length - k + k := by omega
  simp [applyEdit, span, ArrayGap.splice, List.drop_eq_nil_of_le h]

def eligible (a : List Tag) :=
  !a.isEmpty && a.all (fun v => decide (v = Tag.token))

-- The gap may be arbitrarily large. Never build it to decide eligibility.
def compact (a : List Tag) (i r : Nat) (xs : List Tag) (k : Nat) :=
  let n := max a.length i - min (a.length - i) r + xs.length - k
  if a.length < i then decide (n ≤ a.length) && eligible (a.take n)
  else eligible ((a.take i ++ xs ++ a.drop (i+r)).take n)

theorem compactExact (a : List Tag) (i r : Nat) (xs : List Tag) (k : Nat) :
    compact a i r xs k =
      eligible (applyEdit (ArrayGap.splice Tag.nilValue a i r xs) (.pop k)) := by
  rw [popPrefix, ArrayGap.size]
  unfold compact ArrayGap.splice
  dsimp only
  generalize max a.length i - min (a.length - i) r + xs.length - k = n
  split
  next h =>
    rw [List.take_of_length_le (Nat.le_of_lt h), List.append_assoc, List.append_assoc]
    by_cases hn : n ≤ a.length
    · rw [List.take_append_of_le_length hn]
      simp [hn]
    · obtain ⟨d, hd⟩ := Nat.exists_eq_succ_of_ne_zero (show i - a.length ≠ 0 by omega)
      obtain ⟨m, hm⟩ := Nat.exists_eq_succ_of_ne_zero (show n - a.length ≠ 0 by omega)
      rw [List.take_append, hm, hd, List.replicate_succ]
      simp [hn, eligible]
  next h => simp [Nat.sub_eq_zero_of_le (Nat.le_of_not_gt h)]

example : compact [.token] 1000000000000 1 [.external] 1000000000000 = true := by decide +kernel
example : compact [.token] 1000000000000 1 [.token] 999999999999 = false := by decide +kernel

#print axioms compactExact
end Mutable
