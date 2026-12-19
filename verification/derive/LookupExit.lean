import Lean.Data.Json
namespace LookupExit
inductive Page where
  | missingNode | missingAttribute | href (text : String)
  deriving Lean.FromJson
def select : Page → Except String String
  | .missingNode => .error "attributes"
  | .missingAttribute => .error "text"
  | .href t => .ok t

theorem normal : select p = .ok t ↔ p = .href t := by
  cases p <;> simp [select]
example : select (.href "") = .ok "" := rfl

structure Sample where
  page : Page
  text : Option String
  failure : Option String
  deriving Lean.FromJson

def matchesSample (s : Sample) : Bool :=
  match select s.page with
  | .error method => s.text.isNone && s.failure == some method
  | .ok v => s.text == some v && s.failure.isNone

theorem checked (h : matchesSample s = true) (ret : s.text = some t) :
    s.page = .href t := by
  apply normal.mp
  unfold matchesSample at h
  split at h <;> simp_all
end LookupExit
#print axioms LookupExit.normal
#print axioms LookupExit.checked
open Lean LookupExit
def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let .ok ds := Json.parse data >>= fromJson? (α := List Sample)
    | throw (IO.userError "invalid certificate")
  IO.println (toJson (ds.map matchesSample)).compress
