import Lean.Data.Json
namespace PredicateExit
inductive Value where
  | boolean (b : Bool)
  | absent
  | other
inductive Leaf where
  | yes | no | predicate | safePredicate | absent
deriving Lean.FromJson, DecidableEq

inductive Returns : Leaf → Value → Prop where
  | yes : Returns .yes (.boolean true)
  | no : Returns .no (.boolean false)
  | pred : Returns .predicate (.boolean b)
  | safe : Returns .safePredicate (.boolean b)
  | nilReceiver : Returns .safePredicate .absent
  | absent : Returns .absent .absent

inductive Code where
  | leaf (x : Leaf)
  | branch (l r : Code)
  | guardExit (early rest : Code)
  | raised
inductive Run : Code → Value → Prop where
  | done : Returns x v → Run (.leaf x) v
  | left : Run x v → Run (.branch x y) v
  | right : Run y v → Run (.branch x y) v
  | escape : Run x v → Run (.guardExit x y) v
  | proceed : Run y v → Run (.guardExit x y) v

def leaves : Code → List Leaf
  | .leaf x => [x]
  | .branch l r | .guardExit l r => leaves l ++ leaves r
  | .raised => []

theorem cover (h : Run c v) : ∃ x ∈ leaves c, Returns x v := by
  induction h with
  | done h => exact ⟨_, by simp [leaves], h⟩
  | left _ ih | escape _ ih =>
    obtain ⟨x,h,r⟩ := ih
    exact ⟨x,List.mem_append_left _ h,r⟩
  | right _ ih | proceed _ ih =>
    obtain ⟨x,h,r⟩ := ih
    exact ⟨x,List.mem_append_right _ h,r⟩

def nullable (xs : List Leaf) := xs.contains .absent || xs.contains .safePredicate

theorem sound (h : Run c v) :
    (∃ b, v = .boolean b) ∨ (nullable (leaves c) = true ∧ v = .absent) := by
  obtain ⟨x,m,r⟩ := cover h
  cases r <;> simp [nullable, m]

example : Run (.branch (.leaf .yes) (.leaf .safePredicate)) .absent :=
  .right (.done .nilReceiver)
end PredicateExit
#print axioms PredicateExit.sound
open PredicateExit
def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let .ok rows := Lean.Json.parse data >>= Lean.fromJson? (α := List (List Leaf))
    | throw (IO.userError "invalid leaves")
  for row in rows do
    if row.isEmpty then throw (IO.userError "no normal evidence")
    IO.println (if nullable row then "bool | nil" else "bool")
