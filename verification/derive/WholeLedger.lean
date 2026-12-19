import Lean.Data.Json
namespace WholeLedger
structure Slot where
  id : String
  derived : Option String
  decoded : Option String
  deriving Lean.FromJson

structure Group where
  key : String
  slots : List Slot
  initializer : Bool
  declared : Bool
  deriving Lean.FromJson

def eligible (g : Group) :=
  g.slots.all (fun s => s.derived.isSome) ||
  (g.initializer && g.slots.getLast?.any (fun s => s.derived.isNone) &&
    g.slots.dropLast.all (fun s => s.derived.isSome))

def valid (g : Group) :=
  !g.slots.isEmpty && g.declared == eligible g &&
  g.slots.all (fun s => s.decoded == (if g.declared then s.derived else none))

theorem correspondence {g} (ok : valid g = true) :
    (g.declared = true ↔ eligible g = true) ∧
    ∀ s ∈ g.slots, ∀ t, s.decoded = some t ↔
      g.declared = true ∧ s.derived = some t := by
  simp [valid] at ok
  refine ⟨by rw [ok.1.2], ?_⟩
  intro s hs t
  rw [ok.2 s hs]
  cases g.declared <;> simp

theorem complete {g} (ok : valid g = true) (all : ∀ s ∈ g.slots, s.derived.isSome = true) :
    ∀ s ∈ g.slots, s.decoded = s.derived := by
  have full : eligible g = true := by simp [eligible]; exact Or.inl all
  have present := (correspondence ok).1.mpr full
  simp [valid,present] at ok
  exact ok.2
#print axioms correspondence
#print axioms complete
end WholeLedger
open Lean WholeLedger
def main (args : List String) : IO Unit := do
  let [file] := args | throw (IO.userError "ledger")
  let groups ← IO.ofExcept (fromJson? (α := List Group) (← IO.ofExcept (Json.parse (← IO.FS.readFile file))))
  let ids := (groups.flatMap Group.slots).map Slot.id
  unless groups.length == 769 && ids.length == 1143 && decide ids.Nodup && groups.all valid do
    throw (IO.userError "invalid cohort or mismatched signature")
  IO.println (toJson (groups.filter Group.declared |>.map Group.key)).compress
