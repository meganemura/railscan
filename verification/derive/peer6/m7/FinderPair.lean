import FinderStages
import Lean.Data.Json
open StoryFinder FinderStages
namespace FinderPair

-- StoryFinder.Result.story abstracts one record of the selected class.
def emitFor (model : String) (scalar kept : Bool) (stages : List Bool) :=
  if eligible (summary scalar kept stages) then model ++ "?"
  else "(" ++ model ++ " | ::Array[" ++ model ++ "] | nil)"

def accepts (model ty : String) (r : Result) :=
  (ty = model ++ "?" ∧ r ≠ .many) ∨
  ty = "(" ++ model ++ " | ::Array[" ++ model ++ "] | nil)"

theorem sound (model : String) (h : FinderStages.Exit scalar kept stages r) :
    accepts model (emitFor model scalar kept stages) r := by
  unfold emitFor
  split
  · rename_i good
    exact .inl ⟨rfl,(criterion _).mp good r (simulation.mp h)⟩
  · exact .inr rfl

-- Each possible fallback must be checked under its own hypotheses.
structure Arm where
  scalar : Bool
  kept : Bool
  stages : List Bool
  deriving Lean.FromJson

def good (a : Arm) := eligible (summary a.scalar a.kept a.stages)

theorem allArms (arms : List Arm) :
    arms.all good = true ↔ ∀ a ∈ arms, ∀ r,
      FinderStages.Exit a.scalar a.kept a.stages r → r ≠ .many := by
  rw [List.all_eq_true]
  constructor
  · exact fun f a h r run => (criterion _).mp (f a h) _ (simulation.mp run)
  · exact fun f a h => (criterion _).mpr fun r run => f a h r (simulation.mpr run)

#print axioms sound
#print axioms allArms
end FinderPair
open FinderPair

def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse data >>= Lean.fromJson? (α := List Arm))
  IO.println (Lean.toJson (rows.map fun a =>
    ["::Story","::Comment"].map fun m => emitFor m a.scalar a.kept a.stages)).compress
