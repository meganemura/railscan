import SatCore
open Saturation
namespace Withdraw
structure Case where
  dropIds : List Nat
  kept : Trace
  deriving Lean.FromJson

def cut (rules : List Rule) (ids : List Nat) :=
  rules.filter (fun r => !(ids.contains r.head))

theorem excluded (ok : validate (cut rules ids) xs = true)
    (d : i ∈ ids) : i ∉ xs := by
  intro mem
  have bound : Closed (cut rules ids) (fun k => k ∉ ids) := by
    intro r hr _ _
    simpa using (List.mem_filter.mp hr).2
  exact traceBound bound (by simp) (Bool.and_eq_true _ _ |>.mp ok).1 _ mem d

#print axioms excluded
end Withdraw
def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let (rs,cs) ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Rule × List Withdraw.Case))
  IO.println (Lean.toJson (cs.map fun c => validate (Withdraw.cut rs c.dropIds) c.kept)).compress
