import StoryFinder
namespace FinderStages
open StoryFinder

-- True means no normal continuation for this receiver at this stage.
inductive Pass : List Bool → Prop
  | done : Pass []
  | next : Pass xs → Pass (false :: xs)

theorem passes : Pass xs ↔ xs.any id = false := by
  induction xs with
  | nil => exact ⟨fun _ => rfl,fun _ => .done⟩
  | cons b xs ih =>
    cases b
    · constructor
      · intro h; cases h with | next t => exact ih.mp t
      · exact fun h => .next (ih.mpr h)
    · constructor
      · intro h; cases h
      · simp

inductive Exit (scalar kept : Bool) (stages : List Bool) : Result → Prop
  | absent : Exit scalar kept stages .missing
  | found : Exit scalar kept stages .story
  | bypass : scalar = false → kept = false → Exit scalar kept stages .many
  | finish : scalar = false → Pass stages → Exit scalar kept stages .many

def summary (scalar kept : Bool) (stages : List Bool) : Evidence :=
  ⟨scalar,kept,stages.any id⟩

theorem simulation :
    Exit scalar kept stages r ↔ Normal (summary scalar kept stages) r := by
  constructor
  · intro h
    cases h with
    | absent => exact .absent
    | found => exact .found
    | bypass a b => exact .bypass a b
    | finish a b => exact .dispatch a (passes.mp b)
  · intro h
    cases h with
    | absent => exact .absent
    | found => exact .found
    | bypass a b => exact .bypass a b
    | dispatch a b => exact .finish a (passes.mpr b)

theorem narrow : (∀ r, Exit scalar kept stages r → r ≠ .many) ↔
    (scalar || kept && stages.any id) = true := by
  simp only [simulation]
  exact (criterion _).symm

theorem checked (h : Exit scalar kept stages r) :
    contains (emit (summary scalar kept stages)) r := sound (simulation.mp h)

#print axioms narrow
#print axioms checked
end FinderStages
open FinderStages StoryFinder
def main (args : List String) : IO Unit := do
  for scalar in [false,true] do
    for keep in [false,true] do
      for read in [false,true] do
        for write in [false,true] do
          let ty := emit (summary scalar keep [read,write])
          let path := args.head! ++ s!"/stage-{scalar}-{keep}-{read}-{write}.rbs"
          IO.FS.writeFile path s!"class ::Story\nend\nmodule ::StoryFinder\n  def find_story: () -> {ty}\nend\n"
