import ValueCoverage
namespace ReaderPage
open LbReaders ValueCoverage

def offset : V → Option Int
  | .old (.num n) => some ((n-1)*20)
  | _ => none

theorem subtractable (ok : derive true slots e f = some ["::Integer"])
    (run : Run slots e f log v) : ∃ n, offset v = some n := by
  have m := allValues ok run v (by simp)
  cases v with
  | old x => cases x <;> simp [tag,PathSemantics.tag,render,grammar,offset] at *
  | klass o => cases o <;> simp [tag,ValueCoverage.singleton] at m
  | _ => simp [tag] at m

theorem bypass {e : ReaderBypass.Entry} (h : e.allocate = true) (slots : Slots) (f : Field) :
    ∃ v, Run slots e f [] v ∧ offset v = none :=
  ⟨.old .nil,.blank (.inr (.bypass h)),rfl⟩

example : offset (.old (.num (-1))) = some (-40) := by decide
#print axioms subtractable
#print axioms bypass
end ReaderPage

open ReaderPage LbReaders
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let fields ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "parser.json")) >>= Lean.fromJson? (α := List Field))
  let slots ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "roots20.json")) >>= Lean.fromJson? (α := Slots))
  let [f] := fields.filter (fun x => x.owner == "::Search" && x.name == "page") | throw (IO.userError "page")
  unless derive true slots ⟨false,true,false⟩ f == some ["::Integer"] &&
    derive true slots ⟨true,true,false⟩ f == some ["::Integer","nil"] do throw (IO.userError "drift")
