import BranchCover
open BranchCover
namespace ForwardDomain

-- Input lists are post-binding. A nonlocal exit before dispatch must be
-- ruled out independently by the source-to-forwarding correspondence.
structure Target where
  zero : Bool
  returns : List String
  deriving Lean.FromJson

structure Evidence where
  targets : List Target
  result : List String
  deriving Lean.FromJson

def valid (e : Evidence) :=
  e.targets.all Target.zero &&
  check ⟨e.targets.map Target.returns, e.result⟩

def normalAt (sem : String → V → Prop) (t : Target)
    (pos : List V) (kw : List (String × V)) (v : V) :=
  (t.zero = true → pos = [] ∧ kw = []) ∧ admits sem t.returns v

theorem forward {e : Evidence} (ok : valid e = true)
    (hit : t ∈ e.targets) (normal : normalAt sem t pos kw v) :
    pos = [] ∧ kw = [] ∧ admits sem e.result v := by
  obtain ⟨all,paths⟩ := Bool.and_eq_true_iff.mp ok
  obtain ⟨hp,hk⟩ := normal.1 (List.all_eq_true.mp all t hit)
  exact ⟨hp,hk,covered sem paths (List.mem_map.mpr ⟨t,hit,rfl⟩) normal.2⟩

#print axioms forward
end ForwardDomain

#eval show IO Unit from do
  let raw ← IO.FS.readFile (← IO.getEnv "FORWARD_CERT").get!
  let cs ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List ForwardDomain.Evidence))
  IO.println (Lean.toJson (cs.map ForwardDomain.valid)).compress
