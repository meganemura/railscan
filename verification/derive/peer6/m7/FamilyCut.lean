import Lean.Data.Json
namespace FamilyCut
structure Snapshot where
  baseId : String
  targets : List (String × Nat)
  deriving Lean.FromJson
structure Case where
  observed : Snapshot
  available : List Nat
  deriving Lean.FromJson

def check (fixed : Snapshot) (c : Case) :=
  decide (fixed.baseId = c.observed.baseId) &&
  decide (fixed.targets = c.observed.targets) &&
  c.observed.targets.all (fun p => decide (p.2 ∈ c.available))

theorem covered {key : String} {slot : Nat} (ok : check fixed c = true) (member : (key,slot) ∈ c.observed.targets) :
    fixed.baseId = c.observed.baseId ∧ (key,slot) ∈ fixed.targets ∧ slot ∈ c.available := by
  simp only [check,Bool.and_eq_true,decide_eq_true_eq,List.all_eq_true] at ok
  exact ⟨ok.1.1,ok.1.2.symm ▸ member,ok.2 _ member⟩

theorem invalid {key : String} {slot : Nat} {fixed : Snapshot} {c : Case} (gone : (key,slot) ∈ fixed.targets) (missing : slot ∉ c.available) :
    check fixed c = false := by
  cases h : check fixed c with
  | false => rfl
  | true =>
    have same := of_decide_eq_true (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp h).1).2
    rw [same] at gone
    exact False.elim (missing (covered h gone).2.2)
#print axioms covered
#print axioms invalid
end FamilyCut

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let (fixed, cs) ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := FamilyCut.Snapshot × List FamilyCut.Case))
  IO.println (Lean.toJson (cs.map (FamilyCut.check fixed))).compress
