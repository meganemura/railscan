import Lean.Data.Json
namespace BlockCaller
inductive Params where
  | ignore | one | strictZero
  deriving Lean.FromJson

def bind (p : Params) (args : List String) : Option (List String) :=
  match p with
  | .ignore => some []
  | .one => some [args.headD "nil"]
  | .strictZero => if args.isEmpty then some [] else none

theorem ignores (args) : bind .ignore args = some [] := rfl
theorem exactOne (arg : String) : bind .one [arg] = some [arg] := rfl
example : bind .strictZero ["builder"] = none := rfl
end BlockCaller
namespace BlockCaller
structure Case where
  params : Params
  args : List String
  locals : List String
  deriving Lean.FromJson

def accepts (c : Case) := bind c.params c.args == some c.locals

theorem linked (c : Case) (ok : accepts c = true) :
    bind c.params c.args = some c.locals := by simpa [accepts] using ok
#print axioms linked
end BlockCaller
open Lean BlockCaller
def main (args : List String) : IO Unit := do
  let .ok cs := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List Case)
    | throw (IO.userError "invalid case")
  IO.println (toJson (cs.map accepts)).compress
