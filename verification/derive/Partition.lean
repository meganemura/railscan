import Lean.Data.Json

namespace Registration

-- Preserve duplicates so the site checker can reject them.
structure Row where
  rule : String
  site : String
  owner : String
  payload : String
  deriving Lean.FromJson, Lean.ToJson, DecidableEq

def select (key : String) (rows : List Row) : List Row :=
  rows.filter fun r => r.owner == key && r.rule != "rails.string.cast.upcase"

theorem membership {r : Row} {key rows} :
    r ∈ select key rows ↔
      r ∈ rows ∧ r.owner = key ∧ r.rule ≠ "rails.string.cast.upcase" := by
  simp [select]

theorem locality (key : String) (xs ys : List Row)
    (irrelevant : ∀ r ∈ ys, r.owner ≠ key ∨ r.rule = "rails.string.cast.upcase") :
    select key (xs ++ ys) = select key xs := by
  have empty : select key ys = [] := by
    apply List.eq_nil_iff_forall_not_mem.mpr
    intro r h
    obtain ⟨hy,ho,hr⟩ := membership.mp h
    exact (irrelevant r hy).elim (fun h => h ho) hr
  unfold select at *
  rw [List.filter_append, empty, List.append_nil]

#print axioms membership
#print axioms locality
end Registration

open Lean Registration
def main (args : List String) : IO Unit := do
  let [file] := args | throw (IO.userError "expected rows")
  let raw ← IO.ofExcept (Json.parse (← IO.FS.readFile file))
  let rows ← IO.ofExcept (fromJson? (α := List Row) raw)
  let keys := (rows.map Row.owner).eraseDups
  IO.println (toJson (keys.map fun key => (key, (select key rows).map Row.payload))).compress
