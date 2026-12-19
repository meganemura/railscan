namespace Sigfactory.SpanCoverage

-- Half-open byte ranges within one file, sorted by start.
abbrev Span := Nat × Nat

def check (limit : Nat) : Nat → List Span → List Span → Bool
  | _, [], [] => true
  | _, [], _ :: _ => false
  | _, _ :: _, [] => false
  | cursor, x :: xs, y :: ys =>
    decide (x = y ∧ cursor ≤ y.1 ∧ y.1 < y.2 ∧ y.2 ≤ limit) &&
      check limit y.2 xs ys

private theorem both {x y : Bool} (h : (x && y) = true) : x = true ∧ y = true := by
  cases x <;> cases y <;> first | exact ⟨rfl, rfl⟩ | contradiction

def Inside (limit cursor : Nat) (s : Span) : Prop :=
  cursor ≤ s.1 ∧ s.1 < s.2 ∧ s.2 ≤ limit

-- Every requested span is present, no extra is admitted, and no byte
-- can be claimed twice. The inventory's relation to Ruby is separate.
theorem sound {limit cursor required supplied}
    (ok : check limit cursor required supplied = true) :
    required = supplied ∧
    (∀ s ∈ required, Inside limit cursor s) ∧
    supplied.Pairwise (fun a b => a.2 ≤ b.1) := by
  induction required generalizing cursor supplied with
  | nil =>
    cases supplied with
    | nil => exact ⟨rfl, (fun _ h => by cases h), .nil⟩
    | cons => contradiction
  | cons x xs ih =>
    cases supplied with
    | nil => contradiction
    | cons y ys =>
      rw [check] at ok
      have ok := both ok
      obtain ⟨eq, lower, nonempty, upper⟩ := of_decide_eq_true ok.1
      obtain ⟨rest, valid, ordered⟩ := ih ok.2
      subst x
      subst ys
      refine ⟨rfl, ?_, .cons (fun s h => (valid s h).1) ordered⟩
      intro s member
      cases member with
      | head => exact ⟨lower, nonempty, upper⟩
      | tail _ h =>
        obtain ⟨start, size, bound⟩ := valid s h
        exact ⟨Nat.le_trans lower (Nat.le_trans (Nat.le_of_lt nonempty) start), size, bound⟩

end Sigfactory.SpanCoverage
