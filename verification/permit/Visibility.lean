import Permit

namespace Permit.Visibility

-- No deterministic checker over the visible summary can distinguish
-- executions with equal summaries. Safety ranges over all executions,
-- not just the boot on which the evidence was collected.
variable {Execution Summary : Type}

def Safe (observe : Execution → Summary) (container : Execution → Prop)
    (check : Summary → Bool) : Prop :=
  ∀ e, check (observe e) = true → container e

theorem mustReject {observe : Execution → Summary} {container : Execution → Prop}
    {check : Summary → Bool} (safe : Safe observe container check)
    {base alternate : Execution} (same : observe base = observe alternate)
    (bad : ¬ container alternate) : check (observe base) = false := by
  cases h : check (observe base) with
  | false => rfl
  | true => exact False.elim (bad (safe alternate ((congrArg check same).symm.trans h)))

-- Minimal abstract countermodel for two independent hidden effects.
-- Evaluation outside the source may activate a refinement. A callback
-- after installation may replace state even in an ordinary context.
structure ExecutionState (Snapshot : Type) where
  snapshot : Snapshot
  lexicalOrdinary : Bool
  statePreserved : Bool

variable {S : Type}
def returnsContainer (e : ExecutionState S) : Prop :=
  e.lexicalOrdinary = true ∧ e.statePreserved = true

def contextOnly (e : ExecutionState S) := (e.snapshot, e.lexicalOrdinary)
def stateOnly (e : ExecutionState S) := (e.snapshot, e.statePreserved)

theorem contextInsufficient (s : S) (check : S × Bool → Bool)
    (safe : Safe contextOnly returnsContainer check) : check (s, true) = false :=
  mustReject safe (base := ⟨s, true, true⟩) (alternate := ⟨s, true, false⟩)
    rfl (fun h => by cases h.2)

theorem stateInsufficient (s : S) (check : S × Bool → Bool)
    (safe : Safe stateOnly returnsContainer check) : check (s, true) = false :=
  mustReject safe (base := ⟨s, true, true⟩) (alternate := ⟨s, false, true⟩)
    rfl (fun h => by cases h.1)

#print axioms mustReject
#print axioms contextInsufficient
#print axioms stateInsufficient
end Permit.Visibility
