import Body
open Body
namespace DmlTail
inductive Tail where
  | count (rule : String)
  | compare (child : Tail)
  | forward (child : Tail)
  | transaction (child : Tail)
  deriving Lean.FromJson

def infer (active : List String) : Tail → Option String
  | .count k => if k ∈ active && (k == "update_all" || k == "delete_all")
      then some "::Integer" else none
  | .compare a => if infer active a = some "::Integer" then some "bool" else none
  | .forward a => infer active a
  | .transaction a =>
    if "transaction" ∈ active && infer active a == some "::Integer" then some "::Integer?" else none

-- An execution of a normal result path, after successful prefix evaluation.
inductive Run (api : String → V → Prop) : Tail → V → Prop
  | count : api k v → Run api (.count k) v
  | compare : Run api a (.num i) → Run api (.compare a) (.bool (i == j))
  | forward : Run api a v → Run api (.forward a) v
  | commit : Run api a v → Run api (.transaction a) v
  | skippedOrRollback : Run api (.transaction a) .null

def fits (ty : String) (v : V) :=
  (ty = "::Integer" ∧ ∃ i, v = .num i) ∨
  (ty = "bool" ∧ ∃ b, v = .bool b) ∨
  (ty = "::Integer?" ∧ (v = .null ∨ ∃ i, v = .num i))

theorem sound (sync : ∀ k ∈ active, ∀ v, api k v → ∃ i, v = V.num i)
    (run : Run api e v) (ok : infer active e = some ty) : fits ty v := by
  induction run generalizing ty with
  | count h =>
    rw [infer] at ok
    split at ok
    · rename_i g
      simp only [Bool.and_eq_true,decide_eq_true_eq] at g
      cases ok
      exact .inl ⟨rfl,sync _ g.1 _ h⟩
    · contradiction
  | compare =>
    rw [infer] at ok
    split at ok
    · cases ok; exact .inr (.inl ⟨rfl,_,rfl⟩)
    · contradiction
  | forward _ ih => exact ih ok
  | commit _ ih =>
    rw [infer] at ok
    split at ok
    · rename_i g
      simp only [Bool.and_eq_true,beq_iff_eq] at g
      cases ok
      have h := ih g.2
      simp [fits] at h
      exact .inr (.inr ⟨rfl,.inr h⟩)
    · contradiction
  | skippedOrRollback =>
    rw [infer] at ok
    split at ok
    · cases ok; exact .inr (.inr ⟨rfl,.inl rfl⟩)
    · contradiction
#print axioms sound
end DmlTail

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson?
    (α := List (List String × DmlTail.Tail)))
  IO.println (Lean.toJson (cases.map fun (a,e) => DmlTail.infer a e)).compress
