import Lean.Data.Json
namespace ViewMutation
variable {V : Type}
abbrev Heap (V : Type) := Nat → V

-- All includers address the same cell. A normal writer returns its argument.
def store (h : Heap V) (k : Nat) (v : V) : V × Heap V :=
  (v,fun i => if k = i then v else h i)

theorem identity (h : Heap V) (k : Nat) (v : V) (P : V → Prop) (input : P v) :
    (store h k v).1 = v ∧ P (store h k v).1 ∧ (store h k v).2 k = v := by
  simp [store,input]

def Valid (openKeys : List Nat) (initial h : Heap V) :=
  ∀ k, k ∉ openKeys → h k = initial k

inductive Run (openKeys : List Nat) : Heap V → Heap V → Prop
  | stop h : Run openKeys h h
  | write {h h' k} (v : V) : Run openKeys h h' → k ∈ openKeys →
      Run openKeys h (store h' k v).2

theorem preserve {keys : List Nat} {initial h : Heap V} (r : Run keys initial h) :
    Valid keys initial h := by
  induction r with
  | stop => intro _ _; rfl
  | @write h' k v _ mem ih =>
    intro j closed
    have ne : k ≠ j := fun eq => closed (eq ▸ mem)
    simpa [store,ne] using ih j closed

def keep (keys deps : List Nat) := deps.all fun k => !keys.contains k

theorem projection {keys deps : List Nat} {a b : Heap V} {T : Type} {read : Heap V → T}
    (depends : ∀ x y, (∀ k ∈ deps, x k = y k) → read x = read y)
    (run : Run keys a b) (eligible : keep keys deps) : read b = read a := by
  apply depends
  intro k mem
  apply preserve run
  simpa using List.all_eq_true.mp eligible k mem

example : (store (fun _ => false) 1 true).2 1 ≠ false := by decide
#print axioms identity
#print axioms projection
end ViewMutation

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let deps ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List (List Nat)))
  let rows := (List.range 16).map fun n =>
    deps.map (ViewMutation.keep ((List.range 4).filter (Nat.testBit n)))
  IO.println (Lean.toJson rows).compress
