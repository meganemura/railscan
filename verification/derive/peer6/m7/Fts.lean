import TemplateCore
open TemplateArgs
namespace Fts

structure Row where
  title : String
  content : String

inductive Rows : List Row → Prop where
  | empty : Rows []
  | select (rows) (fts : ∀ r ∈ rows, ∀ v ∈ [r.title,r.content], v = "nil" ∨ v = "::String") : Rows rows
  | preserve : Rows xs → (∀ r ∈ ys, r ∈ xs) → Rows ys

def enrich (c : Call) : Call :=
  { c with actual := [⟨"0", ["::String","nil"]⟩] }

theorem delivered (ok : live f (enrich c) = true)
    (rows : Rows xs) (item : r ∈ xs) (column : v ∈ [r.title,r.content]) :
    ∃ p ∈ c.formal, "0" = p.key ∧ v ∈ p.tags := by
  induction rows with
  | empty => simp at item
  | select _ fts =>
    apply admitted (a := ⟨"0", ["::String","nil"]⟩) ok (by simp [enrich])
    rcases fts _ item _ column with h|h <;> simp [h]
  | preserve _ sub ih => exact ih (sub _ item)
#print axioms delivered
end Fts
def main (args : List String) : IO Unit := do
  let read := fun (i : Nat) => IO.FS.readFile (System.FilePath.mk (args.drop i).head!)
  let f ← IO.ofExcept (Lean.Json.parse (← read 0) >>= Lean.fromJson? (α := BoundRead.File))
  let inv ← IO.ofExcept (Lean.Json.parse (← read 1) >>= Lean.fromJson? (α := ScopeRead.Inventory))
  let (xs,ids,prior) ← IO.ofExcept (Lean.Json.parse (← read 2) >>= Lean.fromJson?
    (α := List Call × List Nat × List Bool))
  let check := live f
  let after := xs.mapIdx fun i c => if ids.contains i then check (Fts.enrich c) else check c
  unless ScopeRead.validate f inv && xs.length == 88 && xs.map check == prior &&
      ids.eraseDups.length == 6 && ids.all (fun i => prior[i]? == some false && after[i]? == some true) do
    throw (IO.userError "invalid projection")
  IO.println (prior.count true, after.count true)
