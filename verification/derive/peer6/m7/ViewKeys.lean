import Lean.Data.Json
namespace ViewKeys

def check (keys calls : List String) :=
  calls.all fun key => decide (key ∈ keys)

inductive Route (calls : List String) : String → Prop where
  | template : x ∈ calls → Route calls x
  | forward : Route calls x → Route calls x

theorem covered (h : check keys calls = true) (r : Route calls x) : x ∈ keys := by
  induction r with
  | template m => exact of_decide_eq_true (List.all_eq_true.mp h _ m)
  | forward _ ih => exact ih

def spelling (calls : List String) :=
  String.intercalate " | " (calls.map fun k => ":" ++ k)
#print axioms covered
end ViewKeys

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let (keys,calls) ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List String × List String))
  if calls.isEmpty || !ViewKeys.check keys calls then throw (IO.userError "missing translation")
  IO.println (ViewKeys.spelling calls)
