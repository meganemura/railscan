import Repair
namespace Mutable.Outer
open Observer

-- All templates read exactly once on the supplied truthy outside
-- receiver. Unknown iterations are not assumed to follow this grammar.
def edits (kind : Nat) (v : Origin) : List Op :=
  match kind with
  | 0 | 2 => [.edit false (.push v)]
  | 1 => [.copy true false,.edit true (.push v)]
  | 3 => [.edit false (.push .outside),.edit false (.push .outside)]
  | _ => [.barrier]

def value : Nat → Origin
  | 0 => .outside
  | 1 => .fresh true
  | _ => .null

def prior (row : Nat) := edits (row / 24) (value (row / 8 % 3))

-- A local-only proof forgets the state reaching the inner each.
example : retain [] = true ∧ retain (prior 0) = false := by decide +kernel

def agrees (row : Nat) (values : List Tag) (claim : Bool) :=
  decide (row < 96 ∧ values = final (prior row) ∧ claim = retain (prior row))

theorem sound {row values} (ok : agrees row values true = true) :
    values ≠ [] ∧ ∀ x ∈ values, x = Tag.token := by
  obtain ⟨_,rfl,h⟩ := of_decide_eq_true ok
  have yes : check [prior row] [prior row] true = true := by simp [check,← h]
  exact (safe yes (List.mem_singleton.mpr rfl)).2

-- The append may be repaired by a dominating full replacement.
theorem repair (ops : List Op) (closed : Op.barrier ∉ ops) :
    retain (ops ++ [.edit false (.replace [.fresh true])]) = true := by
  simp [retain,closed,final,List.foldl_append,step,change,applyEdit,span,
    Sigfactory.ArrayGap.splice,tag]

#print axioms sound
#print axioms repair
end Mutable.Outer

namespace Mutable.Outer
open Observer

-- The unconditional reset rule only discards *element* uncertainty.
-- A call retaining a reference may replace dispatch on that very object.
def guarded (row : Nat) :=
  let pre := if row < 72 then prior row else [.barrier]
  pre ++ [.edit false (.replace [.fresh true])]

theorem closedOnly (row : Nat) :
    retain (guarded row) = true ↔ row < 72 := by
  by_cases h : row < 72
  · simp only [guarded,ite_eq_left h]
    have valid : Op.barrier ∉ prior row := by
      unfold prior edits
      split <;> simp_all <;> omega
    simp [repair _ valid,h]
  · simp [guarded,h,retain]

end Mutable.Outer
