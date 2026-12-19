import GeneratedStatus
open GeneratedStatus
namespace StatusCaller
inductive Context where
  | direct | guarded | transaction
  deriving Lean.FromJson

inductive Exit (r : Rule) : Context → Option Bool → Prop
  | tail : Run r v → Exit r ctx v
  | skip : Exit r .guarded none
  | rollback : Exit r .transaction none

def lift (r : Rule) : Context → Rule
  | .direct => .forward r
  | .guarded | .transaction => .wrap r

theorem simulation (path : Exit r ctx v) : Run (lift r ctx) v := by
  cases path with
  | tail run =>
    cases ctx with
    | direct => exact .send run
    | _ => exact .assigned run
  | skip | rollback => exact .interrupted

structure Pair where
  source : Cert
  ctx : Context
  result : String
  deriving Lean.FromJson

def verify (p : Pair) :=
  check p.source && p.result == rbs (bound (lift p.source.rule p.ctx))

theorem composed (h : verify p = true) (path : Exit p.source.rule p.ctx v) :
    (∀ k ∈ p.source.deps, k ∈ p.source.active) ∧ denotes p.result v := by
  simp only [verify,check,Bool.and_eq_true,beq_iff_eq] at h
  refine ⟨fun k hk => List.contains_iff_mem.mp (List.all_eq_true.mp h.1.1.1.2 k hk),?_⟩
  rw [h.2]
  exact render (sound (simulation path))
#print axioms composed
end StatusCaller

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List StatusCaller.Pair))
  IO.println (Lean.toJson (cases.map StatusCaller.verify)).compress
