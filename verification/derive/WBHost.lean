import Lean.Data.Json
namespace WBHost
structure Edge where
  host : String
  owner : String
  sourceModule : String
  decoded : String
  deriving Lean.FromJson

def check (rows : List Edge) :=
  decide (rows.map Edge.host).Nodup && rows.all fun e =>
    e.owner == e.host && e.decoded == e.sourceModule ++ "::ClassMethods"

theorem resolve (ok : check rows = true) (mem : e ∈ rows)
    (dispatch lookup : String → String → Option String)
    (concern : ∀ name, dispatch e.owner name = lookup (e.sourceModule ++ "::ClassMethods") name)
    (name : String) : dispatch e.host name = lookup e.decoded name := by
  simp [check] at ok
  rw [← (ok.2 e mem).1, (ok.2 e mem).2,concern]
#print axioms resolve
end WBHost
open Lean WBHost
def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Json.parse data >>= fromJson? (α := List (List Edge)))
  IO.println (toJson (cases.map check)).compress
