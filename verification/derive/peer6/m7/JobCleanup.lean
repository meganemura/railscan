import JobState
namespace JobCleanup
open JobExit JobState

-- Cell indices identify heap locations, including all cells in a row
-- predicate's footprint. Stack metadata may live in the same heap.
abbrev Heap (D : Type) := Nat → D

def pop (s : Heap D) (slot : Nat) (v : D) : Heap D :=
  fun i => if i = slot then v else s i

structure Layout (D V : Type) where
  footprint : V → Nat → Prop
  relation : V → Prop
  slot : Nat

inductive Cleanup (l : Layout D V) : String → Heap D → V → Heap D → Prop where
  | check : Cleanup l "checkpoint" s v s
  | direct : Cleanup l "withShard" s v s
  | popOnly : ¬ l.relation v → Cleanup l "withShard" s v (pop s l.slot value)
  | load : l.relation v → Cleanup l "withShard" s v (pop changed l.slot value)

structure Frame (m : Sem (Heap D) V) (l : Layout D V) : Prop where
  unwind : ∀ k s v t, (k = "checkpoint" ∨ k = "withShard") → m.unwind k s v t → Cleanup l k s v t
  separate : ∀ s v, m.rowsAt s v → ¬ l.footprint v l.slot
  array : ∀ s v, m.rowsAt s v → ¬ l.relation v
  localRows : ∀ s t v, m.rowsAt s v → (∀ i, l.footprint v i → s i = t i) → m.rowsAt t v

theorem stable (f : Frame m l) (k : String) (key : k = "checkpoint" ∨ k = "withShard") : Stable m k := by
  intro s v t u h
  cases f.unwind k s v t key u with
  | check | direct => exact h
  | load rel => exact (f.array s v h rel).elim
  | popOnly =>
    apply f.localRows s _ v h
    intro i hi
    have ne : i ≠ l.slot := by
      intro eq
      rw [eq] at hi
      exact f.separate s v h hi
    simp [pop,ne]

theorem checked (f : Frame m l) (api : Rules m) (run : Exit m p s v t)
    (keys : ∀ k ∈ required p, k = "checkpoint" ∨ k = "withShard") :
    ∃ k ∈ infer p, allow m t v k :=
  selective api run (fun k h => stable f k (keys k h))

example : (pop (fun _ => true) 0 false) 0 ≠ true := by decide
#print axioms checked
end JobCleanup

namespace JobCleanup
-- Concrete rows are a vector of cell indices. Every referenced cell
-- must contain a row of string keys and integer values.
inductive Cell where
  | row (entries : List (String × Int))
  | metadata | other

inductive Value where
  | array (ids : List Nat)
  | relation | null | success

def containsRows (s : Heap Cell) (v : Value) : Prop :=
  ∃ ids, v = .array ids ∧ ∀ i ∈ ids, ∃ fields, s i = .row fields

def layout (slot : Nat) : Layout Cell Value where
  footprint := fun v i => ∃ ids, v = .array ids ∧ i ∈ ids
  relation := (· = .relation)
  slot := slot

theorem localRows (h : containsRows s v)
    (same : ∀ i, (layout slot).footprint v i → s i = t i) : containsRows t v := by
  obtain ⟨ids,eq,rows⟩ := h
  refine ⟨ids,eq,?_⟩
  intro i hi
  rw [← same i ⟨ids,eq,hi⟩]
  exact rows i hi

theorem separated (h : containsRows s v) (stackCell : s slot = Cell.metadata) :
    ¬(layout slot).footprint v slot := by
  obtain ⟨ids,rfl,rows⟩ := h
  rintro ⟨js,e,mem⟩
  cases e
  obtain ⟨_,eq⟩ := rows slot mem
  rw [stackCell] at eq
  contradiction

theorem concrete (h : containsRows s v) (stackCell : s slot = Cell.metadata)
    (u : Cleanup (layout slot) k s v t) : containsRows t v := by
  cases u with
  | direct | check => exact h
  | load rel =>
    obtain ⟨ids,rfl,_⟩ := h
    cases rel
  | popOnly =>
    apply localRows (slot := slot) h
    intro i hi
    have ne : i ≠ slot := fun e => separated h stackCell (e ▸ hi)
    simp [pop,layout,ne]

#print axioms concrete
end JobCleanup

namespace JobCleanup
open JobExit JobState
theorem rowResult {m : Sem (Heap Cell) Value}
    (typed : ∀ s v, m.rowsAt s v ↔ containsRows s v)
    (unwind : ∀ k s v t, (k = "checkpoint" ∨ k = "withShard") →
      m.unwind k s v t → s slot = Cell.metadata ∧ Cleanup (layout slot) k s v t)
    (api : Rules m) (run : Exit m p s v t)
    (keys : ∀ k ∈ required p, k = "checkpoint" ∨ k = "withShard") :
    ∃ k ∈ infer p, allow m t v k := by
  refine selective api run ?_
  intro k mem a x b u rows
  obtain ⟨cell,clean⟩ := unwind k a x b (keys k mem) u
  exact (typed b x).mpr (concrete ((typed a x).mp rows) cell clean)
#print axioms rowResult
end JobCleanup
