import Outer

namespace Mutable.Once
open Observer

-- A certified single-entry wrapper holds an ordinary, effect-free
-- iteration primitive, a disjoint binder and a linear prefix. Conditions
-- are separate fields so an unknown fact never defaults to true.
structure Block where
  one : Bool
  primitive : Bool
  binderSafe : Bool
  linear : Bool
  setup : List Op
  inside : List Op

def prefixOK (b : Block) :=
  b.one && b.primitive && b.binderSafe && b.linear &&
    decide (Op.barrier ∉ b.setup ++ b.inside)

def allow (b : Block) := prefixOK b && retain (b.setup ++ b.inside)

-- Execute the two parts separately; the array is looked up only at the
-- read, after the block-local prefix has changed the environment.
def read (b : Block) :=
  let entry := b.setup.foldl step start
  let s := b.inside.foldl step entry
  s.heap (s.env false)

theorem once {b : Block} (yes : allow b = true) :
    read b ≠ [] ∧ ∀ x ∈ read b, x = Tag.token := by
  have kept := (Bool.and_eq_true_iff.mp yes).2
  have ok : check [b.setup ++ b.inside] [b.setup ++ b.inside] true = true := by
    simp [check,kept]
  have obs := (safe ok (List.mem_singleton.mpr rfl)).2
  simpa only [read,final,List.foldl_append] using obs

theorem lastReset (setup inside : List Op)
    (closed : Op.barrier ∉ setup ++ inside) :
    allow ⟨true,true,true,true,setup,inside ++ [.edit false (.replace [.fresh true])]⟩ = true := by
  simp only [allow,prefixOK,← List.append_assoc,Outer.repair _ closed]
  simpa using closed

-- Removing the one-visit premise would incorrectly allow this second read.
example : retain [] = true ∧ retain [.edit false (.push .outside)] = false := by decide +kernel

#print axioms once
#print axioms lastReset
end Mutable.Once
