import ViewYieldCore
namespace OptionalEmit
open ViewYield
inductive Route where
  | editor (trix : Bool)
  | autoForm (standard : Bool)
  deriving Lean.FromJson

-- None means no delivery, distinct from a zero argument invocation.
inductive Deliver : Route → Bool → Bool → Option (List String) → Prop where
  | noBlock : Deliver r false v none
  | bypass : Deliver (.editor true) true true none
  | capture : Emit ⟨.capture,false⟩ args → Deliver (.editor true) true false (some args)
  | form : Emit ⟨.form,b⟩ args → Deliver (.autoForm b) true v (some args)
  | other : Deliver (.editor false) true v (some args)

def vector : Route → Option (List String)
  | .editor true => some []
  | .autoForm true => some [formClass]
  | _ => none

theorem delivered (run : Deliver r hasBlock supplied (some args))
    (ok : vector r = some xs) : args = xs := by
  cases run with
  | capture h => cases h; exact (Option.some.inj ok)
  | form h =>
    cases h with
    | form => exact (Option.some.inj ok)
    | custom => cases ok
  | other => cases ok

structure Line where
  route : Route
  lhs : String
  rhs : String
  before : String
  after : String
  args : List String
  deriving Lean.FromJson

def render (l : Line) (xs : List String) :=
  l.lhs ++ " ?{ (" ++ String.intercalate ", " xs ++ ") -> untyped } -> " ++ l.rhs

def check (l : Line) :=
  vector l.route == some l.args && l.before == render l ["?"] && l.after == render l l.args

theorem output {l : Line} (ok : check l = true)
    (run : Deliver l.route b v (some args)) : l.after = render l args := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
  rw [delivered run ok.1.1]
  exact ok.2
#print axioms output
end OptionalEmit
open Lean OptionalEmit
def main (args : List String) : IO Unit := do
  let .ok ls := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List Line)
    | throw (IO.userError "invalid lines")
  IO.println (toJson (ls.map check)).compress
