import Lean.Data.Json
namespace ConstructorSet

inductive Source where
  | plain | poly | delegated | unknown
  deriving Lean.FromJson

inductive Method where
  | build | create | bang
  deriving Lean.FromJson, DecidableEq

structure Row where
  source : Source
  method : Method
  present : Bool
  deriving Lean.FromJson

def infer : Source → Method → Option Bool
  | .plain, _ => some true
  | .poly, _ => some false
  | .delegated, m => some (decide (m = .build))
  | .unknown, _ => none

def check (r : Row) := infer r.source r.method == some r.present

-- Only these two generators contribute at the selected names.
def Produced (poly delegated : Bool) (m : Method) :=
  poly = false ∨ (delegated = true ∧ m = .build)

inductive Matches : Source → Bool → Bool → Prop where
  | plain : Matches .plain false false
  | poly : Matches .poly true false
  | delegated : Matches .delegated true true
  | unknown : Matches .unknown p d

theorem exactSet {r : Row} (ok : check r = true) (facts : Matches r.source p d) :
    r.present = true ↔ Produced p d r.method := by
  obtain ⟨s,m,b⟩ := r
  change Matches s p d at facts
  cases facts <;> cases m <;> cases b <;> simp_all [check,infer,Produced]

theorem uncertain (m b) : check ⟨.unknown,m,b⟩ = false := by simp [check,infer]
#print axioms exactSet
end ConstructorSet
open Lean ConstructorSet
def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List Row)
    | throw (IO.userError "invalid rows")
  IO.println (toJson (rows.map check)).compress
