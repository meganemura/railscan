import Lean.Data.Json

namespace TupleFlow

-- One row per reachable normal exit. Missing evidence for a used
-- column is not an unreachable exit.
structure Query where
  arity : Nat
  index : Nat
  rows : List (List (Option String))
  deriving Lean.FromJson

def valid (q : Query) (row : List (Option String)) :=
  row.length == q.arity && (row[q.index]?.join).isSome

def project (q : Query) : Option (List String) :=
  if !q.rows.isEmpty && q.index < q.arity && q.rows.all (valid q)
  then some (q.rows.filterMap fun row => row[q.index]?.join).eraseDups
  else none

theorem covers {q ts row} (ok : project q = some ts) (path : row ∈ q.rows) :
    row.length = q.arity ∧ ∃ t ∈ ts, row[q.index]? = some (some t) := by
  unfold project at ok
  split at ok
  · rename_i h
    cases ok
    have hv := List.all_eq_true.mp (Bool.and_eq_true_iff.mp h).2 row path
    simp only [valid,Bool.and_eq_true,beq_iff_eq] at hv
    refine ⟨hv.1,?_⟩
    obtain ⟨t,ht⟩ := Option.isSome_iff_exists.mp hv.2
    refine ⟨t,List.mem_eraseDups.mpr (List.mem_filterMap.mpr ⟨row,path,ht⟩),?_⟩
    cases eq : row[q.index]? with
    | none => simp [eq] at ht
    | some x => simp [eq] at ht; rw [ht]
  · contradiction

theorem missing {q row} (path : row ∈ q.rows) (gap : row[q.index]?.join = none) :
    project q = none := by
  cases eq : project q with
  | none => rfl
  | some ts =>
    obtain ⟨_,t,_,h⟩ := covers eq path
    simp [h] at gap

theorem supported {q ts t} (ok : project q = some ts) (h : t ∈ ts) :
    ∃ row ∈ q.rows, row[q.index]?.join = some t := by
  unfold project at ok
  split at ok
  · cases ok
    exact List.mem_filterMap.mp (List.mem_eraseDups.mp h)
  · contradiction

#print axioms supported
#print axioms covers
#print axioms missing
end TupleFlow

open Lean TupleFlow
def main (args : List String) : IO Unit := do
  let [file] := args | throw (IO.userError "expected certificate list")
  let data ← IO.ofExcept (Json.parse (← IO.FS.readFile file))
  let qs ← IO.ofExcept (fromJson? (α := List Query) data)
  IO.println (toJson (qs.map project)).compress
