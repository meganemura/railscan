import TemplateCore
open TemplateArgs
namespace Form

def domain := ["::Page","::Section","::Picture","nil"]

inductive Render : String → Prop where
  | fresh : Render "nil"
  | edit : v ∈ domain → Render v

def enrich (c : Call) : Call :=
  { c with actual := [⟨"0", domain⟩, ⟨"id", ["::String"]⟩] }

theorem delivered (ok : live f (enrich c) = true) (run : Render v) :
    ∃ p ∈ c.formal, "0" = p.key ∧ v ∈ p.tags := by
  apply admitted (a := ⟨"0", domain⟩) ok (by simp [enrich])
  cases run with
  | fresh => simp [domain]
  | edit h => exact h

example : Render "nil" := .fresh
#print axioms delivered
end Form
def main (args : List String) : IO Unit := do
  let read := fun (i : Nat) => IO.FS.readFile (System.FilePath.mk (args.drop i).head!)
  let f ← IO.ofExcept (Lean.Json.parse (← read 0) >>= Lean.fromJson? (α := BoundRead.File))
  let inv ← IO.ofExcept (Lean.Json.parse (← read 1) >>= Lean.fromJson? (α := ScopeRead.Inventory))
  let (xs,ids,prior) ← IO.ofExcept (Lean.Json.parse (← read 2) >>= Lean.fromJson?
    (α := List Call × List Nat × List Bool))
  let check := live f
  let after := xs.mapIdx fun i c => if ids.contains i then check (Form.enrich c) else check c
  unless ScopeRead.validate f inv && xs.length == 88 && xs.map check == prior &&
      ids.eraseDups.length == 3 && ids.all (fun i => prior[i]? == some false && after[i]? == some true) do
    throw (IO.userError "invalid projection")
  IO.println (prior.count true, after.count true)
