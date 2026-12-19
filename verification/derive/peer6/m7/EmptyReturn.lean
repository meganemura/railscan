import Body
open Body
namespace EmptyReturn
structure Row where
  site : String
  source : String
  prism : Bool
  ripper : Bool
  result : String
  deriving Lean.FromJson, DecidableEq

def check (rows : List Row) :=
  decide ((rows.map Row.site).Nodup) &&
  rows.all fun r => r.prism && r.ripper && r.result == "nil"

def permits (ty : String) (v : V) := ty = "nil" ∧ v = .null

-- Only the selected body, after binding arguments and evaluating defaults.
theorem included {w : World} {s post : State} {n : Nat} {v : V}
    (ok : check rows = true) (member : row ∈ rows)
    (exit : Allows w n (.node "nil" "" []) s (.normal v) post) :
    permits row.result v ∧ post = s := by
  have h := List.all_eq_true.mp (Bool.and_eq_true_iff.mp ok).2 row member
  have ty := beq_iff_eq.mp (Bool.and_eq_true_iff.mp h).2
  have run := exit.1
  cases n with
  | zero => cases run
  | succ =>
    change (Outcome.normal V.null,s) = (Outcome.normal v,post) at run
    cases run
    exact ⟨⟨ty,rfl⟩,rfl⟩
#print axioms included
end EmptyReturn

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let rs ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List EmptyReturn.Row))
  let test := EmptyReturn.check
  IO.println (Lean.toJson (rs.length, [test rs,test (rs ++ rs),
    test (rs.map fun r => {r with result := "bool"}),
    test (rs.map fun r => {r with ripper := false})])).compress
