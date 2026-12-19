import Association
namespace Poly
open Association

-- Ruby short-circuiting preserves a truthy first operand verbatim.
def flag (b : Bool) : Val := if b then .positive else .negative
def fallback (v : Val) (b : Bool) : Val :=
  match v with
  | .missing | .negative => flag b
  | x => x

theorem boolean (h : accepts c .maybeBool v) : accepts c .boolean (fallback v b) := by
  cases v <;> cases b <;> simp_all [accepts,fallback,flag]

theorem current : accepts c .boolean (fallback (dirty fk present fresh) tag) :=
  boolean dirtyBound

theorem previous : accepts c .boolean (fallback (flag saved) tag) := by
  apply boolean
  cases saved <;> simp [accepts,flag]

example : dirty false false none = .missing ∧
    fallback (dirty false false none) false = .negative := by exact ⟨rfl,rfl⟩

structure Row where
  owner : String
  name : String
  key : String
  tag : String
  binding : String
  deriving Lean.FromJson

def emit (r : Row) :=
  if r.key == r.name ++ "_id" && r.tag == r.name ++ "_type" &&
     r.binding == r.owner ++ "::GeneratedAssociationMethods" then
    some s!"class ::{r.owner}\n  def {r.name}_changed?: () -> bool\n  def {r.name}_previously_changed?: () -> bool\n  def reset_{r.name}: () -> false\nend\n"
  else none

#print axioms current
#print axioms previous
end Poly
open Poly
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let fs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "poly.json")) >>= Lean.fromJson? (α := List Row))
  let mut raw := ""
  for f in fs do
    let some row := emit f | throw (IO.userError f.name)
    for bad in [{f with tag := ""},{f with key := ""},{f with binding := ""}] do
      unless (emit bad).isNone do throw (IO.userError "withdrawal")
    raw := raw ++ row
  IO.FS.writeFile (dir ++ "poly.rbs") raw
