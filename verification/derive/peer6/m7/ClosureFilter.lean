import OwnerClosure
import Bundle
namespace ClosureFilter
open OwnerClosure Bundle
def selected (ns : List Node) (m : Member) :=
  m.owner != "::Search" || ns.any (fun n => n.key == m.name && n.keep)
def accepted (ns : List Node) (original actual : List Member) :=
  validGraph ns && decide (original.filter (selected ns) = actual)
where validGraph := OwnerClosure.valid

theorem exactRows (ok : accepted ns original actual = true) :
    ∀ m, m ∈ actual ↔ m ∈ original ∧ (m.owner ≠ "::Search" ∨ kept ns m.name) := by
  have eq := of_decide_eq_true (Bool.and_eq_true_iff.mp ok).2
  intro m
  rw [← eq]
  simp [selected,kept]

theorem retained (ok : accepted ns original actual = true)
    (can : Closed ns p) (n : Node) (mem : n ∈ ns) (yes : p n.key)
    (inFile : m ∈ original) (name : m.name = n.key) : m ∈ actual := by
  have h : OwnerClosure.valid ns = true := (Bool.and_eq_true_iff.mp ok).1
  exact (exactRows ok m).mpr ⟨inFile,.inr ⟨n,mem,name.symm,maximal h can n mem yes⟩⟩
#print axioms exactRows
#print axioms retained
end ClosureFilter

open Bundle OwnerClosure ClosureFilter
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let graphs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "closure_inputs.json")) >>= Lean.fromJson? (α := List (List Node)))
  let outs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "closure_outputs.json")) >>= Lean.fromJson? (α := List (List Member)))
  let original ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "bundle.json")) >>= Lean.fromJson? (α := Input))
  unless graphs.length == 26 && outs.length == 24 && Bundle.valid original.parts original.output do
    throw (IO.userError "shape")
  for ns in graphs, out in outs do
    unless accepted ns original.output out do throw (IO.userError "output")
