import Lean.Data.Json
namespace ClassList
structure Row where
  key : String
  classes : List String
  active : List String
  frozen : Bool
  deriving Lean.FromJson

def render (xs : List String) :=
  "::Array[" ++ String.intercalate " | " (xs.map fun k => "singleton(" ++ k ++ ")") ++ "]"

def check (r : Row) (d : String × String) :=
  r.frozen && !r.classes.isEmpty && r.classes.all (fun s => r.active.contains s) &&
  r.key == d.1 && render r.classes == d.2

-- The singleton interpretation comes from the current class environment.
def unionOf (resolve : String → α) (xs : List String) (v : α) :=
  ∃ k ∈ xs, v = resolve k

theorem checked {α : Type} {initial current : List α} (resolve : String → α) (exceptionClass : α → Prop)
    (ok : check r d = true) (ancestry : ∀ k ∈ r.active, exceptionClass (resolve k))
    (literal : initial = r.classes.map resolve)
    (frame : r.frozen = true → current = initial) :
    r.key = d.1 ∧ render r.classes = d.2 ∧
    ∀ v ∈ current, unionOf resolve r.classes v ∧ exceptionClass v := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
  refine ⟨ok.1.2,ok.2,?_⟩
  rw [frame ok.1.1.1.1,literal]
  intro v hv
  obtain ⟨k,hk,rfl⟩ := List.mem_map.mp hv
  exact ⟨⟨k,hk,rfl⟩,ancestry k (List.contains_iff_mem.mp (List.all_eq_true.mp ok.1.1.2 k hk))⟩
#print axioms checked
end ClassList
def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson?
    (α := List (ClassList.Row × (String × String))))
  IO.println (Lean.toJson (cases.map fun (r,d) => ClassList.check r d)).compress
