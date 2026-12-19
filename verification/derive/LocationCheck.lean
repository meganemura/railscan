import Lean.Data.Json
namespace LocationCheck
structure Site where
  owner : String
  single : Bool
  name : String
  path : String
  line : Nat
  sha : String
deriving Lean.FromJson, DecidableEq

structure Input where
  expected : Site
  candidates : List Site
  observed : Option Site
deriving Lean.FromJson

def aligned (x : Input) : Bool :=
  decide (x.candidates = [x.expected] ∧ x.observed = some x.expected)

theorem agreement {x : Input} (h : aligned x = true) :
    x.candidates = [x.expected] ∧ x.observed = some x.expected := by
  simpa [aligned] using h
end LocationCheck
open Lean LocationCheck
#print axioms agreement
def main (args : List String) : IO Unit := do
  let json ← IO.ofExcept (Json.parse (← IO.FS.readFile args.head!))
  let xs ← IO.ofExcept (fromJson? (α := List Input) json)
  IO.println (toJson (xs.map aligned)).compress
