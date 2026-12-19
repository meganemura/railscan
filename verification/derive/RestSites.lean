import Lean.Data.Json
namespace RestSites
structure Evidence where
  calls : List (List String)
  declared : List String
  deriving Lean.FromJson

def check (e : Evidence) :=
  e.calls.flatten.all e.declared.contains && e.declared.all e.calls.flatten.contains

theorem exactDomain (ok : check e = true) :
    ∀ x, x ∈ e.declared ↔ ∃ args ∈ e.calls, x ∈ args := by
  simp only [check,Bool.and_eq_true,List.all_eq_true,List.contains_iff] at ok
  intro x
  rw [← List.mem_flatten]
  exact ⟨ok.2 x,ok.1 x⟩

theorem least (ok : check e = true)
    (covers : ∀ args ∈ e.calls, ∀ x ∈ args, x ∈ (other : List String)) :
    ∀ x ∈ e.declared, x ∈ other := by
  intro x member
  obtain ⟨args,h,m⟩ := (exactDomain ok x).1 member
  exact covers args h x m
end RestSites
#print axioms RestSites.exactDomain
#print axioms RestSites.least
open Lean RestSites
def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let .ok ds := Json.parse data >>= fromJson? (α := List Evidence)
    | throw (IO.userError "invalid certificate")
  IO.println (toJson (ds.map check)).compress
