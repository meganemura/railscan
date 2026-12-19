-- Model the nil skip rule for ordinary expression evaluation only.
-- A non-nil receiver may dispatch arbitrarily or fail before returning.
namespace Navigation
inductive Receiver where
  | nil | other
inductive Chain : Nat → Receiver → Receiver → Nat → Prop where
  | done (v) : Chain 0 v v 0
  | skip {n v k} : Chain n .nil v k → Chain (n+1) .nil v k
  | send {n w v k} : Chain n w v k → Chain (n+1) .other v (k+1)

theorem noSend {n v k} (h : Chain n .nil v k) : v = .nil ∧ k = 0 := by
  induction n with
  | zero => cases h; exact ⟨rfl, rfl⟩
  | succ n ih =>
    cases h with
    | skip rest => exact ih rest

theorem existsSkip (n : Nat) : Chain n .nil .nil 0 := by
  induction n with
  | zero => exact .done _
  | succ _ ih => exact .skip ih

#print axioms noSend
end Navigation
