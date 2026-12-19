import SatCore
open Saturation
namespace Manifest
structure Version where
  boot : String
  sources : List String
  deriving Lean.FromJson

def valid (a : Version) :=
  !a.boot.trimAscii.isEmpty && !a.sources.isEmpty &&
    a.sources.all (fun x => !x.trimAscii.isEmpty) && decide a.sources.Nodup

def fresh (a b : Version) :=
  valid a && valid b && a.boot == b.boot && decide (a.sources.Perm b.sources)

def gate (a b : Version) (rules : List Rule) :=
  if fresh a b then rules else []

theorem stale (dead : fresh a b = false)
    (ok : validate (gate a b rules) xs = true) : xs = [] := by
  simp only [gate,dead,Bool.false_eq_true,ite_false] at ok
  cases xs with
  | nil => rfl
  | cons => simp [validate,order] at ok

theorem current (ok : validate (gate a b rules) xs = true) (mem : i ∈ xs) :
    a.boot = b.boot ∧ a.sources.Perm b.sources ∧ ∀ P, Closed rules P → P i := by
  cases h : fresh a b with
  | false => simp [stale h ok] at mem
  | true =>
    simp only [gate,h,ite_true] at ok
    simp only [fresh,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq] at h
    exact ⟨h.1.2,h.2,(traceExact ok).mp mem⟩

#print axioms stale
#print axioms current

structure Batch where
  old : Version
  rules : List Rule
  snapshots : List (Version × Trace)
  deriving Lean.FromJson
end Manifest
def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let b ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := Manifest.Batch))
  let checks := b.snapshots.map fun (v,t) =>
    (Manifest.fresh b.old v,validate (Manifest.gate b.old v b.rules) t)
  IO.println (Lean.toJson checks).compress
