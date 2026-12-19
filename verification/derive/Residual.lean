import Lean.Data.Json
namespace Residual
inductive Mode where
  | init | guarded | unused
  deriving Lean.FromJson
structure Entry where
  mode : Mode
  leaves : List String
  bound : List String
  projection : String
  credited : Bool
  deriving Lean.FromJson

def expected : Mode → String
  | .init => "privateVoid"
  | .guarded | .unused => "absent"

def check (e : Entry) : Bool :=
  !e.credited && e.projection == expected e.mode &&
    match e.mode with
    | .unused => e.leaves.isEmpty && e.bound.isEmpty
    | _ => !e.leaves.isEmpty && e.bound == e.leaves.eraseDups

-- A last assignment returns its RHS; the constructor protocol discards it.
inductive Finish (e : Entry) : String → Prop where
  | assign : e.mode = .init → t ∈ e.leaves → Finish e t
  | validate : e.mode = .guarded → t ∈ e.leaves → Finish e t

theorem sound (ok : check e = true) (run : Finish e t) :
    t ∈ e.bound ∧ e.credited = false ∧ e.projection = expected e.mode := by
  cases run with
  | assign m h | validate m h =>
    simp [check,m] at ok
    simp [ok.2.2,h,ok.1,m]

theorem noFakeInput (ok : check e = true) (m : e.mode = .unused) :
    e.bound = [] ∧ e.credited = false := by
  simp [check,m] at ok
  exact ⟨ok.2.2,ok.1.1⟩
end Residual
#print axioms Residual.sound
#print axioms Residual.noFakeInput
open Lean Residual
def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let .ok es := Json.parse data >>= fromJson? (α := List Entry)
    | throw (IO.userError "invalid certificate")
  IO.println (toJson (es.map check)).compress
