import State
namespace Permit.Inventory

-- The independent source inventory is also the order of the wire rows.
-- Never infer deadness from absence in a boot trace.
inductive Reach where
  | live | dead | unknown
  deriving DecidableEq

structure Origin where
  path : Path
  callerSha : String
  helperSha : String
  install : Nat × Nat
  clean : Nat × Nat
  permit : Nat × Nat
  context : String
  reach : Reach
  deriving DecidableEq

structure Evidence where
  origin : Origin
  facts : Row

def active (inputs : List Origin) :=
  inputs.filter (fun o => decide (o.reach = Reach.live))

def demand (owner caller : String) (inputs : List Origin) : Demand :=
  ⟨owner, caller, (active inputs).map Origin.path⟩

def aligned (owner caller : String) (inputs : List Origin) (rows : List Evidence) : Bool :=
  decide ((inputs.map Origin.path).Nodup ∧
          rows.map Evidence.origin = active inputs) &&
  inputs.all (fun o => decide (o.reach ≠ Reach.unknown)) &&
  rows.all fun r => decide (r.facts.owner = owner ∧ r.facts.caller = caller ∧
                             r.facts.path = r.origin.path)

-- listed and rows may both be incomplete. Neither determines inputs.
def check (owner caller : String) (inputs listed : List Origin)
    (rows : List Evidence) (rbs : String) : Bool :=
  decide (inputs = listed) && aligned owner caller inputs rows &&
  accepts (demand owner caller inputs) (rows.map Evidence.facts) rbs

theorem noDoubleCut {owner caller inputs listed rows rbs o}
    (needed : o ∈ inputs) (missing : o ∉ listed) :
    check owner caller inputs listed rows rbs = false := by
  have neq : inputs ≠ listed := fun h => missing (h ▸ needed)
  simp [check, neq]

-- The independent inventory covers syntax. Exclusion of dead sites is
-- a separate semantic duty. Send includes the exact receiver and result.
variable {V : Type} {w : World V}
def Complete (w : World V) (d : Demand) (inputs : List Origin) : Prop :=
  ∀ y, w.returns d y → ∃ o ∈ inputs, ∃ x, w.send o.path x y
def DeadSound (w : World V) (inputs : List Origin) : Prop :=
  ∀ o ∈ inputs, o.reach = .dead → ∀ x y, ¬ w.send o.path x y

theorem coverage {owner caller inputs rows}
    (ok : aligned owner caller inputs rows = true)
    (all : Complete w (demand owner caller inputs) inputs) (dead : DeadSound w inputs) :
    Covered w (demand owner caller inputs) := by
  intro y ret
  obtain ⟨o, ho, x, sent⟩ := all y ret
  have known := (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp ok).1).2
  have notUnknown : o.reach ≠ .unknown := of_decide_eq_true (List.all_eq_true.mp known o ho)
  have live : o.reach = .live := by
    cases h : o.reach with
    | live => rfl
    | dead => exact False.elim (dead o ho h x y sent)
    | unknown => exact False.elim (notUnknown h)
  exact ⟨o.path, List.mem_map.mpr ⟨o, List.mem_filter.mpr ⟨ho, decide_eq_true live⟩, rfl⟩, x, sent⟩

theorem derive {owner caller inputs listed rows rbs}
    (ok : check owner caller inputs listed rows rbs = true)
    (all : Complete w (demand owner caller inputs) inputs) (dead : DeadSound w inputs)
    (facts : Facts w (rows.map Evidence.facts)) (runs : State.Traces w) (api : RailsPermit w) :
    declaration (demand owner caller inputs) = rbs ∧
    ∀ y, w.returns (demand owner caller inputs) y → w.parameters y := by
  obtain ⟨pre, accepted⟩ := Bool.and_eq_true_iff.mp ok
  have cover := coverage (Bool.and_eq_true_iff.mp pre).2 all dead
  exact (State.application accepted facts cover runs api).2

#print axioms derive
#print axioms noDoubleCut
end Permit.Inventory
