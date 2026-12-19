import Lean.Data.Json
namespace ExceptRow
structure Evidence where
  columns : List (String × List String)
  decoded : List String
deriving Lean.FromJson
def check (e : Evidence) := e.columns.all fun (k,ts) =>
  k == "id" || ts.all e.decoded.contains

def project (xs : List (String × String)) := xs.filter fun p => p.1 != "id"

theorem sound (ok : check e = true)
    (source : ∀ p ∈ xs, ∃ ts, (p.1,ts) ∈ e.columns ∧ p.2 ∈ ts)
    (member : (k,t) ∈ project xs) : k ≠ "id" ∧ t ∈ e.decoded := by
  simp [project] at member
  obtain ⟨ts,col,ty⟩ := source _ member.1
  have found := List.all_eq_true.mp ok _ col
  simp [member.2] at found
  exact ⟨member.2,found _ ty⟩
end ExceptRow
#print axioms ExceptRow.sound
open Lean ExceptRow
def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let .ok ds := Json.parse data >>= fromJson? (α := List Evidence)
    | throw (IO.userError "invalid certificate")
  IO.println (toJson (ds.map check)).compress
