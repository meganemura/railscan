import Lean
namespace RequestMerge
structure Row where
  base : String
  query : String
  status : String
  joint : String
  deriving Lean.FromJson

def applyChange (before after cur : String) :=
  if after = before then cur else after

def mix (r : Row) (query status : Bool) :=
  applyChange r.base (if status then r.status else r.base)
    (if query then r.query else r.base)

def valid (r : Row) :=
  (r.query == r.base || r.status == r.base) && mix r true true == r.joint

theorem commute (ok : valid r = true) :
    applyChange r.base r.query r.status = r.joint ∧
    applyChange r.status r.base r.joint = r.query ∧
    applyChange r.query r.base r.joint = r.status := by
  simp [valid,mix,applyChange] at ok ⊢
  grind

#print axioms commute
end RequestMerge
open RequestMerge
def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Row))
  unless rows.length == 45 && rows.all valid &&
      rows.all (fun r => !valid {r with joint := r.base}) do throw (IO.userError "merge")
  IO.println rows.length
