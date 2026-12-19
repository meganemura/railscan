import Lean.Data.Json
namespace Whole
structure Entry where
  key : String
  visibility : String
  branches : List String
  deriving DecidableEq, Lean.FromJson

def check (expected decoded : List Entry) : Bool :=
  decide (expected = decoded) && expected.all fun x => !x.branches.isEmpty

theorem exactBranch {expected decoded : List Entry} {i j : Nat}
    (ok : check expected decoded = true)
    (position : expected[i]? = some row)
    (variant : row.branches[j]? = some signature) :
    ∃ read, decoded[i]? = some read ∧ read.key = row.key ∧
      read.visibility = row.visibility ∧ read.branches[j]? = some signature := by
  simp only [check,Bool.and_eq_true,decide_eq_true_eq] at ok
  rw [← ok.1]
  exact ⟨row,position,rfl,rfl,variant⟩

-- The semantics of the decoded signatures and the expected method soundness
-- remain parameters. No implication runs from parse success to runtime safety.
theorem transport {Safe : Entry → Prop} {expected decoded : List Entry}
    (ok : check expected decoded = true)
    (sound : ∀ e ∈ expected, Safe e) : ∀ e ∈ decoded, Safe e := by
  simp only [check,Bool.and_eq_true,decide_eq_true_eq] at ok
  rwa [← ok.1]
#print axioms exactBranch
#print axioms transport
end Whole

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let (es,ds) ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Whole.Entry × List Whole.Entry))
  IO.println (Lean.toJson (Whole.check es ds)).compress
