namespace TraceEvidence

-- A reading contains the original arguments, actual block and exit kind.
-- Compatibility is deliberately separate from the observation.
variable {Obs Call : Type}
def reject (candidate : Obs → List Call) (fits : Call → Bool) (o : Obs) :=
  (candidate o).all (fun c => !fits c)

theorem rejected {candidate : Obs → List Call} {fits : Call → Bool}
    (covered : actual ∈ candidate o) (bad : reject candidate fits o = true) :
    fits actual = false := by
  have h := List.all_eq_true.mp bad actual covered
  simpa using h

-- A certificate of success needs the universal direction too.
theorem confirmed {candidate : Obs → List Call} {fits : Call → Bool}
    (covered : actual ∈ candidate o) (ok : (candidate o).all fits = true) :
    fits actual = true := List.all_eq_true.mp ok actual covered

inductive Exit where | ordinaryNil | breakValue deriving DecidableEq

def event : Exit → Option Nat
  | .ordinaryNil | .breakValue => none

def allowed : Exit → Bool
  | .ordinaryNil => false
  | .breakValue => true

theorem ambiguous : ¬ ∃ verdict : Option Nat → Bool, ∀ e, verdict (event e) = allowed e := by
  rintro ⟨f,h⟩
  have a := h .ordinaryNil
  have b := h .breakValue
  simp [event,allowed] at a b
  simp [a] at b

-- The same problem appears when a supplied value and a default coincide.
example : reject (fun _ : Unit => [false]) id () = true ∧
    reject (fun _ : Unit => [false,true]) id () = false := by decide
#print axioms rejected
#print axioms confirmed
#print axioms ambiguous
end TraceEvidence

namespace TraceEvidence
-- Restricted Time.new controls. The precision value is always 9 when
-- supplied. Entry locals alone do not distinguish omission.
structure TimeInput where
  text : Bool
  precisionGiven : Bool
  zoneGiven : Bool
  deriving DecidableEq

def accepts (i : TimeInput) := i.text || !i.precisionGiven

theorem lostPresence : ¬ ∃ verdict : Bool → Bool, ∀ i : TimeInput,
    verdict i.text = accepts i := by
  rintro ⟨f,h⟩
  have a := h ⟨false,false,false⟩
  have b := h ⟨false,true,false⟩
  simp [accepts] at a b
  simp [a] at b

theorem sufficient (a b : TimeInput) (same : a.text = b.text)
    (presence : a.precisionGiven = b.precisionGiven) :
    accepts a = accepts b := by simp [accepts,same,presence]

#print axioms lostPresence
#print axioms sufficient
end TraceEvidence
