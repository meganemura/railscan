import Lean.Data.Json
namespace ExternalParents

structure Edge where
  child : String
  parent : String
  deriving Lean.FromJson, DecidableEq

def agrees (facts decoded : List Edge) : Bool :=
  decide (facts = decoded) &&
    decide ((facts.map Edge.child).eraseDups.length = facts.length)

inductive Chain (edges : List Edge) : String → String → Prop where
  | refl (x) : Chain edges x x
  | step {x y z} : Edge.mk x y ∈ edges → Chain edges y z → Chain edges x z

theorem sound {facts decoded : List Edge} (ok : agrees facts decoded = true)
    {Value : Type} (has : String → Value → Prop)
    (nominal : ∀ e ∈ facts, ∀ v, has e.child v → has e.parent v)
    {x y : String} (path : Chain decoded x y) {v} (start : has x v) : has y v := by
  simp only [agrees, Bool.and_eq_true, decide_eq_true_eq] at ok
  have same := ok.1
  subst decoded
  induction path with
  | refl => exact start
  | step edge _ ih => exact ih (nominal _ edge v start)

#print axioms sound
end ExternalParents
open ExternalParents

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let (facts,decoded,changed) ← IO.ofExcept (Lean.Json.parse raw >>=
    Lean.fromJson? (α := List Edge × List Edge × List Edge))
  unless facts.length == 5 && agrees facts decoded && !agrees facts changed do
    throw (IO.userError "wrong nominal binding")
  IO.println facts.length
