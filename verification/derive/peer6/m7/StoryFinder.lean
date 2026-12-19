namespace StoryFinder
inductive Result where
  | missing | story | many
  deriving DecidableEq, Repr
structure Evidence where
  scalar : Bool
  retainsUser : Bool
  arrayIdRaises : Bool
  deriving Repr

-- Alternative exit after the first lookup failed, admin passed and
-- the fallback produced an Array. All other failures have no normal exit.
inductive Normal (e : Evidence) : Result → Prop
  | absent : Normal e .missing
  | found : Normal e .story
  | bypass (array : e.scalar = false) (lost : e.retainsUser = false) : Normal e .many
  | dispatch (array : e.scalar = false) (id : e.arrayIdRaises = false) : Normal e .many

def eligible (e : Evidence) := e.scalar || (e.retainsUser && e.arrayIdRaises)

theorem criterion (e : Evidence) :
    eligible e = true ↔ ∀ r, Normal e r → r ≠ .many := by
  constructor
  · intro ok r h
    cases h <;> simp_all [eligible]
  · intro h
    have a := fun x y => h _ (.bypass x y) rfl
    have b := fun x y => h _ (.dispatch x y) rfl
    unfold eligible
    grind

-- The final if has no else. A truthy result skips the body and yields nil.
inductive Bang (e : Evidence) : Result → Result → Prop
  | skip : Normal e r → r ≠ .missing → Bang e r .missing

theorem bang (run : Bang e r out) : out = .missing := by cases run; rfl

def emit (e : Evidence) :=
  if eligible e then "::Story?" else "(::Story | ::Array[::Story] | nil)"

def contains (ty : String) (r : Result) :=
  (ty = "::Story?" ∧ r ≠ .many) ∨ ty = "(::Story | ::Array[::Story] | nil)"

theorem sound (run : Normal e r) : contains (emit e) r := by
  unfold emit
  split
  · exact .inl ⟨rfl,(criterion e).mp (by assumption) _ run⟩
  · exact .inr rfl

#print axioms criterion
#print axioms sound
#print axioms bang
end StoryFinder
open StoryFinder
def main (args : List String) : IO Unit := do
  for scalar in [false,true] do
    for keep in [false,true] do
      for raises in [false,true] do
        let e := Evidence.mk scalar keep raises
        let path := args.head! ++ s!"/finder-{scalar}-{keep}-{raises}.rbs"
        IO.FS.writeFile path s!"class ::Story\nend\nmodule ::StoryFinder\n  def find_story: () -> {emit e}\n  def find_story!: () -> nil\nend\n"
