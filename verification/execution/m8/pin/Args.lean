namespace Args
inductive Arg where
  | fixed
  | spread (n : Nat)
def arity : List Arg → Nat
  | [] => 0
  | .fixed :: xs => arity xs + 1
  | .spread n :: xs => arity xs + n
theorem positive (xs : List Arg) (h : Arg.fixed ∈ xs) : 0 < arity xs := by
  induction xs with
  | nil => cases h
  | cons x xs ih =>
    cases x with
    | fixed => exact Nat.zero_lt_succ _
    | spread n =>
      have tail : Arg.fixed ∈ xs := by simpa using h
      exact Nat.lt_of_lt_of_le (ih tail) (Nat.le_add_right _ _)
theorem empty : arity [.spread 0] = 0 := rfl
#print axioms positive
#print axioms empty
end Args
