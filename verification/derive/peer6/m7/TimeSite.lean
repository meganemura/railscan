import TraceEvidence
open TraceEvidence
namespace TimeSite

def spelling (i : TimeInput) :=
  let pos := if i.text then "\"2024-01-01 00:00:00\"" else "2012, 7, 3"
  "Time.new(" ++ pos ++ (if i.zoneGiven then ", in: nil" else "") ++
    (if i.precisionGiven then ", precision: 9" else "") ++ ")"

def inputs := [false,true].flatMap fun t =>
  [false,true].flatMap fun p => [false,true].map fun z => TimeInput.mk t p z

def classify (src : String) :=
  (inputs.find? fun i => spelling i == src).map accepts

theorem recovered (i : TimeInput) : classify (spelling i) = some (accepts i) := by
  rcases i with ⟨t,p,z⟩
  cases t <;> cases p <;> cases z <;> decide

theorem witnessed (h : classify src = some verdict) :
    ∃ i, spelling i = src ∧ accepts i = verdict := by
  obtain ⟨i,found,e⟩ := Option.map_eq_some_iff.mp h
  have ok := List.find?_some found
  exact ⟨i,eq_of_beq ok,e⟩

#print axioms recovered
#print axioms witnessed
end TimeSite

def main (args : List String) : IO Unit := do
  for arg in args do
    IO.println (match TimeSite.classify arg with
      | none => "unknown"
      | some true => "accepted"
      | some false => "rejected")
