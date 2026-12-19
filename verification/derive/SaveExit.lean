import Lean.Data.Json
namespace SaveExit

inductive Tail where
| literal | save | destroy
deriving Lean.FromJson, DecidableEq
structure Body where
  tail : Tail
  early : Bool
  transaction : Bool
deriving Lean.FromJson

inductive Result where
| yes | self | nil | raised
deriving DecidableEq

-- The public bang contract is conditional on a successful normal save.
-- A swallowed rollback can surface from a save or an outer transaction.
inductive Exit (b : Body) : Result → Prop
| exception : Exit b .raised
| early : b.early = true → Exit b .nil
| rollback : b.transaction = true → Exit b .nil
| saved : b.tail = .save → Exit b .yes
| swallowed : b.tail = .save → Exit b .nil
| assigned : b.tail = .literal → Exit b .yes
| destroyed : b.tail = .destroy → Exit b .self

def infer (b : Body) : List Result :=
  (if b.tail = .destroy then [.self] else [.yes]) ++
    (if b.early || b.transaction || b.tail == .save then [.nil] else [])

theorem bound {b v} (h : Exit b v) (normal : v ≠ .raised) : v ∈ infer b := by
  cases h <;> simp_all [infer] <;> split <;> simp_all

def encode (owner : String) : Result → String
| .yes => "true"
| .self => owner
| .nil => "nil"
| .raised => "bot"

theorem emitted {b v owner} (h : Exit b v) (normal : v ≠ .raised) :
    encode owner v ∈ (infer b).map (encode owner) :=
  List.mem_map_of_mem (bound h normal)

end SaveExit
open Lean SaveExit
#print axioms emitted
def main (args : List String) : IO Unit := do
  let json ← IO.ofExcept (Json.parse (← IO.FS.readFile args.head!))
  let xs ← IO.ofExcept (fromJson? (α := List (String × Body)) json)
  IO.println (toJson (xs.map fun (m,b) => (infer b).map (encode m))).compress
