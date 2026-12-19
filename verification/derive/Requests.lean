import Params
import Lookup

namespace Requests
structure Site where
  id : String
  param : Option Params.Query
  lookup : Option Lookup.Query
  deriving Lean.FromJson

def derive (s : Site) : Option String :=
  match s.param, s.lookup with
  | some q, none => Params.derive q
  | none, some q => Lookup.infer q
  | _, _ => none

def output (s : Site) := (s.id,derive s)

structure Batch where
  population : List String
  sites : List Site
  actual : List (String × Option String)
  deriving Lean.FromJson

def check (b : Batch) : Bool :=
  decide b.population.Nodup && decide (b.sites.map Site.id = b.population) &&
    decide (b.sites.map output = b.actual)

theorem provenance {b} (ok : check b = true) {key t} (seen : (key,some t) ∈ b.actual) :
    ∃ s ∈ b.sites, s.id = key ∧ derive s = some t := by
  rw [← of_decide_eq_true (Bool.and_eq_true_iff.mp ok).2] at seen
  simpa [output] using seen

theorem complete {b} (ok : check b = true) :
    b.actual.map Prod.fst = b.population := by
  obtain ⟨h,eq⟩ := Bool.and_eq_true_iff.mp ok
  rw [← of_decide_eq_true eq, ← of_decide_eq_true (Bool.and_eq_true_iff.mp h).2]
  simp [List.map_map,Function.comp_def,output]

#print axioms provenance
#print axioms complete
end Requests
open Lean
def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "batches")
  let qs ← IO.ofExcept (fromJson? (α := List Requests.Batch) (← IO.ofExcept (Json.parse (← IO.FS.readFile path))))
  IO.println (toJson (qs.map Requests.check)).compress
