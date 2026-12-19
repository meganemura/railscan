import Joint
import Primary

namespace Bundle
structure Model where
  owner : String
  facts : Primary.Facts
  deriving Lean.FromJson

structure Certificate where
  body : Joint.Certificate
  owners : List String
  models : List Model
  readers : List (String × String)
  deriving Lean.FromJson

def check (c : Certificate) : Bool :=
  Joint.check c.body && decide c.owners.Nodup &&
  decide (c.models.map Model.owner = c.owners) &&
  decide (c.models.map (fun m => (m.owner,Primary.resolve m.facts)) =
    c.readers.map fun p => (p.1,some p.2))

theorem project {c} (ok : check c = true) : Joint.check c.body = true := by
  simp only [check,Bool.and_eq_true] at ok
  exact ok.1.1.1

theorem keyBound {c} (ok : check c = true) {m} (h : m ∈ c.models)
    {V : Type} (holds : String → V → Prop) (v : Option V)
    (dispatch : ∀ a ∈ m.facts.fields, a.name = m.facts.key →
      ∀ x, v = some x → holds a.ty x) :
    ∃ r, (m.owner,r) ∈ c.readers ∧ Primary.optional holds r v := by
  have eq := of_decide_eq_true (Bool.and_eq_true_iff.mp ok).2
  have hit : (m.owner, Primary.resolve m.facts) ∈
      c.models.map (fun n => (n.owner,Primary.resolve n.facts)) :=
    List.mem_map.mpr ⟨m,h,rfl⟩
  rw [eq] at hit
  obtain ⟨⟨k,t⟩,ht,e⟩ := List.mem_map.mp hit
  simp at e
  exact ⟨t,e.1 ▸ ht,Primary.normalBound e.2.symm holds v dispatch⟩

#print axioms project
#print axioms keyBound
end Bundle
open Lean
def main (args : List String) : IO Unit := do
  let [file] := args | throw (IO.userError "bundle")
  let rows ← IO.ofExcept (fromJson? (α := List Bundle.Certificate) (← IO.ofExcept (Json.parse (← IO.FS.readFile file))))
  IO.println (toJson (rows.map Bundle.check)).compress
