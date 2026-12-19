import CallbackCore
open CallbackState
namespace PartialLocal

structure Edge where
  parent : String
  actions : List (List Op)
  passes : Bool
  deriving Lean.FromJson

structure Demand where
  parents : List String
  edges : List Edge
  book : Bool
  deriving Lean.FromJson

def proved (book : Bool) (ops : List Op) :=
  if book then (infer ops).book else (infer ops).leaf

def check (d : Demand) :=
  !d.parents.isEmpty && decide d.parents.Nodup &&
  (d.edges.map Edge.parent == d.parents) &&
  d.edges.all fun e => e.passes && !e.actions.isEmpty && e.actions.all (proved d.book)

theorem allParents (ok : check d = true) (member : p ∈ d.parents) :
    ∃ e ∈ d.edges, e.parent = p ∧ e.passes = true ∧ e.actions ≠ [] ∧
      ∀ ops ∈ e.actions, proved d.book ops = true := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
  rw [← ok.1.2] at member
  obtain ⟨e,he,eq⟩ := List.mem_map.mp member
  have h := List.all_eq_true.mp ok.2 e he
  simp [List.all_eq_true] at h
  exact ⟨e,he,eq,h.1.1,h.1.2,h.2⟩

theorem transferred (ok : check d = true) (eIn : e ∈ d.edges)
    (path : ops ∈ e.actions) (run : Run B L initial ops final)
    (bind : localValue = if d.book then final.book else final.leaf) :
    if d.book then B localValue else L localValue := by
  have a := List.all_eq_true.mp (Bool.and_eq_true_iff.mp ok).2 e eIn
  have h := List.all_eq_true.mp (Bool.and_eq_true_iff.mp a).2 ops path
  rw [bind]
  cases hb : d.book <;> simp [proved,hb] at h ⊢
  · exact (reached run).2 h
  · exact (reached run).1 h
#print axioms transferred
end PartialLocal

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List PartialLocal.Demand))
  IO.println (Lean.toJson (cases.map PartialLocal.check)).compress
