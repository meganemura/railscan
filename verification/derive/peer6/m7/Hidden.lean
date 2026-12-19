import SatCore
open Saturation
namespace Hidden
structure Entry where
  head : Nat
  needs : List Nat
  stamp : String
  deriving Lean.FromJson, DecidableEq

def rules (base now : List Entry) : List Rule :=
  base.map fun e => ⟨e.head,e.needs,decide (e ∈ now)⟩

def project (visible xs : Trace) := xs.filter (· ∈ visible)

def accept (base now : List Entry) (visible xs output : Trace) :=
  validate (rules base now) xs && decide (project visible xs = output)

theorem exactProjection (ok : accept base now visible xs output = true) :
    i ∈ output ↔ i ∈ visible ∧ ∀ P, Closed (rules base now) P → P i := by
  simp only [accept,Bool.and_eq_true,decide_eq_true_eq] at ok
  rw [← ok.2,← traceExact ok.1]
  simp [project,and_comm]

theorem current (ok : accept base now visible xs output = true)
    (mem : i ∈ output) : ∃ e ∈ base, e ∈ now ∧ e.head = i := by
  apply ((exactProjection ok).mp mem).2
  intro r hr live _
  obtain ⟨e,old,rfl⟩ := List.mem_map.mp hr
  exact ⟨e,old,of_decide_eq_true live,rfl⟩

#print axioms exactProjection
#print axioms current
structure Test where
  now : List Entry
  xs : Trace
  output : Trace
  deriving Lean.FromJson
structure Batch where
  base : List Entry
  visible : Trace
  tests : List Test
  deriving Lean.FromJson
end Hidden
def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let b ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := Hidden.Batch))
  IO.println (Lean.toJson (b.tests.map fun t =>
    Hidden.accept b.base t.now b.visible t.xs t.output)).compress
