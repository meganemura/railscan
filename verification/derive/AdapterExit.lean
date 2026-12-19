import Lean.Data.Json
namespace AdapterExit
inductive Action where
  | checkpoint | insert | bounce | required | headers
  deriving Lean.FromJson
inductive Value where
  | absent | success | rows (xs : List (List (String × Int)))
  | fields (xs : List (String × Sum String (List String)))
inductive Returns : Action → Value → Prop where
  | early : Returns .checkpoint .absent
  | pragma : Returns .checkpoint (.rows xs)
  | noColumns : Returns .insert (.rows [])
  | saved : Returns .bounce .success
  | rollback : Returns .bounce .absent
  | skip : Returns .required .absent
  | delegated : Returns .bounce v → Returns .required v
  | eachPair : Returns .headers (.fields xs)

def required : Action → List String
  | .checkpoint => ["nil", "rows"]
  | .insert => ["empty"]
  | .bounce | .required => ["true","nil"]
  | .headers => ["headers"]

def fits : Value → List String → Prop
  | .absent, d => "nil" ∈ d
  | .success, d => "true" ∈ d
  | .rows xs, d => "rows" ∈ d ∨ (xs = [] ∧ "empty" ∈ d)
  | .fields _, d => "headers" ∈ d

def check (a : Action) (d : List String) := (required a).all d.contains

theorem sound (run : Returns a v) (ok : check a d = true) : fits v d := by
  induction run with
  | delegated _ ih => exact ih ok
  | _ => simp [check, required, fits] at * <;> grind
end AdapterExit
#print axioms AdapterExit.sound
open Lean AdapterExit
def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let .ok pairs := Json.parse data >>= fromJson? (α := List (Action × List String))
    | throw (IO.userError "invalid certificate")
  IO.println (toJson (pairs.map fun (a,d) => check a d)).compress
