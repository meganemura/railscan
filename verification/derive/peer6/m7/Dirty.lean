import Lean
namespace Dirty
structure Fact where
  owner : String
  name : String
  field : String
  column : String
  assoc : Bool
  binding : String
  deriving Lean.FromJson

inductive Rule where
  | now | prior | foreign
  deriving DecidableEq

def check (f : Fact) : Option Rule :=
  if f.assoc then
    if f.binding == f.owner ++ "::GeneratedAssociationMethods" &&
        f.column == f.field ++ "_id" && f.name == f.field ++ "_previously_changed?"
    then some .foreign else none
  else if f.binding == f.owner ++ "::GeneratedAttributeMethods" && f.column == f.field then
    if f.name == f.field ++ "_changed?" then some .now
    else if f.name == f.field ++ "_previously_changed?" || f.name == "saved_change_to_" ++ f.field ++ "?"
    then some .prior else none
  else none

structure State where
  pending : List String
  saved : List String

inductive Value where
  | flag (b : Bool)
  | other

inductive Run (f : Fact) (s : State) : Rule → Value → Prop
  | now : Run f s .now (.flag (s.pending.contains f.column))
  | prior : Run f s .prior (.flag (s.saved.contains f.column))
  | foreign : Run f s .foreign (.flag ([f.column].any (s.saved.contains ·)))

def emit (f : Fact) := (check f).map (fun _ => "bool")

theorem normal (ok : emit f = some ty) (matchRule : check f = some r)
    (run : Run f s r v) : ty = "bool" ∧ ∃ b, v = .flag b := by
  simp [emit,matchRule] at ok
  cases run <;> simp [← ok]

theorem revoke (bad : f.binding ≠ f.owner ++ "::GeneratedAssociationMethods")
    (bad' : f.binding ≠ f.owner ++ "::GeneratedAttributeMethods") : emit f = none := by
  simp [emit,check,bad,bad']

#print axioms normal
#print axioms revoke
end Dirty
open Dirty
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let fs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "dirty.json")) >>= Lean.fromJson? (α := List Fact))
  let mut raw := ""
  for f in fs do
    let some ty := emit f | throw (IO.userError f.name)
    unless (emit {f with binding := "Override"}).isNone do throw (IO.userError "binding")
    raw := raw ++ s!"class ::{f.owner}\n  def {f.name}: () -> {ty}\nend\n"
  IO.FS.writeFile (dir ++ "dirty.rbs") raw
