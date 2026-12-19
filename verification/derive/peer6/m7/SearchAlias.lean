import RequestCore
open RequestSearch
namespace SearchAlias

def read (raw : String) : Option (List String) :=
  match raw.splitOn " = " with
  | ["type oauth_request_value",rhs] =>
    if rhs.endsWith "\n" then some ((rhs.dropEnd 1).toString.splitOn " | ") else none
  | _ => none

def check (raw : String) := decide (read raw = some tags)

theorem covers (ok : check raw = true) (vIn : Input v) :
    ∃ xs, read raw = some xs ∧ tag v ∈ xs :=
  ⟨tags, of_decide_eq_true ok, projected vIn⟩

theorem atomExact (ok : check raw = true) (decoded : read raw = some xs)
    (scalar : t ≠ "::Array[::oauth_request_value]") : t ∈ xs ↔ Input (.atom t) := by
  have eq : read raw = some tags := of_decide_eq_true ok
  have same := Option.some.inj (decoded.symm.trans eq)
  subst xs
  constructor
  · intro h
    apply Input.atom
    simpa [tags,scalar] using h
  · exact fun h => projected h
#print axioms covers
#print axioms atomExact
end SearchAlias

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  unless SearchAlias.check raw && tags.all (fun t => !SearchAlias.check (raw.replace t "untyped")) do
    throw (IO.userError "alias drift")
  IO.println tags.length
