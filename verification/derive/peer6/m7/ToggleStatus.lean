import GeneratedStatusCore
open GeneratedStatus
namespace ToggleStatus

-- A status trace through the ordinary writer and save(validate: false).
-- The assignment point of the status wrapper matters, not the DB state.
inductive SaveTrace : Option Bool → Prop where
  | done : SaveTrace (some true)
  | aborted : SaveTrace (some false)
  | absorbed : SaveTrace none

inductive Exit : Option Bool → Prop where
  | delegated : SaveTrace status → Exit status

def recipe := Rule.forward (.forward (.wrap .save))

theorem simulation (run : Exit v) : Run recipe v := by
  cases run with
  | delegated trace =>
    apply Run.send
    apply Run.send
    cases trace with
    | done | aborted => exact .assigned .save
    | absorbed => exact .interrupted

theorem sound (run : Exit v) : denotes "bool?" v :=
  render (GeneratedStatus.sound (simulation run))

theorem needed : Exit none ∧ Exit (some false) ∧ Exit (some true) :=
  ⟨.delegated .absorbed,.delegated .aborted,.delegated .done⟩

#print axioms sound
#print axioms needed
end ToggleStatus
