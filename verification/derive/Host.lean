-- A module body may use the common operations of all receiver classes.
-- Equality of result bounds does not imply equal dispatch.
namespace Host
variable {Receiver Op Value Method : Type}

structure Contract (Receiver Op Value : Type) where
  hosts : List Receiver
  needs : List Op
  offers : Receiver → Op → Bool
  call : Receiver → Op → Value → Prop
  result : Op → Value → Prop
  api : ∀ r op v, offers r op = true → call r op v → result op v

variable (c : Contract Receiver Op Value)

def check : Bool :=
  !c.hosts.isEmpty && c.hosts.all fun r => c.needs.all (c.offers r)

theorem resultBound (ok : check c = true) {r op v}
    (host : r ∈ c.hosts) (use : op ∈ c.needs) (step : c.call r op v) :
    c.result op v := by
  have all := (Bool.and_eq_true_iff.mp ok).2
  have row := List.all_eq_true.mp all r host
  exact c.api r op v (List.all_eq_true.mp row op use) step

theorem rejectMissing {r op} (host : r ∈ c.hosts) (use : op ∈ c.needs)
    (absent : c.offers r op = false) : check c = false := by
  apply Bool.eq_false_iff.mpr
  intro ok
  have row := List.all_eq_true.mp (Bool.and_eq_true_iff.mp ok).2 r host
  have h := List.all_eq_true.mp row op use
  rw [absent] at h
  contradiction

#print axioms resultBound
#print axioms rejectMissing
end Host
