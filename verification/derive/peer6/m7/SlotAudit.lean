import Lean.Data.Json
namespace SlotAudit
structure Row where
  key : String
  value : String
  deriving Lean.FromJson, DecidableEq

def covered (r : Row) := r.value != "untyped" && r.value != "void" && r.value != "bot"
def count (rs : List Row) := (rs.filter covered).length

def check (expected actual : List Row) (reported : Nat) :=
  decide (expected = actual) && decide (count actual = reported)

theorem exact (ok : check expected actual n = true) :
    count expected = n ∧ ∀ i : Nat, expected[i]? = actual[i]? := by
  simp only [check,Bool.and_eq_true,decide_eq_true_eq] at ok
  rw [ok.1]
  exact ⟨ok.2,fun _ => rfl⟩

theorem reorder (p : xs.Perm ys) : count xs = count ys :=
  (p.filter covered).length_eq

#print axioms exact
#print axioms reorder
end SlotAudit
def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let (es,rs) ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List SlotAudit.Row × List SlotAudit.Row))
  let n := SlotAudit.count rs
  let test := SlotAudit.check es
  let swapped := rs.map fun x => if x.value = "bool" then {x with value := "::String"} else x
  let shifted := rs.zipWith (fun x y => {x with key := y.key}) (rs.tail ++ rs.take 1)
  IO.println (Lean.toJson (n,[test rs n,test rs (n+1),test rs.tail n,test (rs ++ rs.take 1) n,test swapped n,test shifted n])).compress
