import SatCore
open Saturation
namespace AliasMask

def retain (xs : List Nat) (owner : Nat) (prior : Bool) :=
  prior && !xs.contains owner

theorem exactSlot (ok : validate rules xs = true) :
    retain xs owner prior = true ↔
    prior = true ∧ ¬ (∀ P, Closed rules P → P owner) := by
  rw [← traceExact ok]
  simp [retain]

theorem caller (ok : validate rules xs = true)
    (edge : Rule.mk i [j] true ∈ rules) (kept : retain xs i prior = true) :
    j ∉ xs := by
  intro gone
  apply ((exactSlot ok).mp kept).2
  intro P closed
  apply closed _ edge rfl
  simp only [List.mem_singleton]
  rintro k rfl
  exact (traceExact ok).mp gone P closed

structure Batch where
  rules : List Rule
  trace : List Nat
  before : List (List Bool)
  after : List (List Bool)
  deriving Lean.FromJson

def check (b : Batch) :=
  validate b.rules b.trace && b.before.length == 613 &&
  b.before.flatten.length == 943 && b.before.all (fun row => !row.isEmpty) &&
  b.after == b.before.zipIdx.map fun (row,i) => row.map (retain b.trace i)

def counts (rows : List (List Bool)) :=
  [rows.flatten.count true, rows.countP (·.all id),
    rows.countP (fun r => r.any id && !(r.all id)), rows.countP (fun r => !(r.any id))]

#print axioms exactSlot
#print axioms caller
end AliasMask

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List AliasMask.Batch))
  IO.println (Lean.toJson (cases.map fun b =>
    if AliasMask.check b then AliasMask.counts b.after else [])).compress
