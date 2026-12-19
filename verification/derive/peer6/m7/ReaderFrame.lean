import Lean
namespace ReaderFrame

structure Field where
  owner : String
  name : String
  deriving Lean.FromJson, DecidableEq
structure Effect where
  owner : Option String
  name : Option String
  deriving Lean.FromJson

def mayTouch (f : Field) (e : Effect) : Bool :=
  (e.owner.isNone || e.owner == some f.owner) &&
  (e.name.isNone || e.name == some f.name)

-- The event is addressed by object identity, irrespective of alias.
structure Event (α : Type) where
  object : Nat
  field : Field
  value : α
def covers (e : Effect) (x : Event α) : Prop :=
  (e.owner = none ∨ e.owner = some x.field.owner) ∧
  (e.name = none ∨ e.name = some x.field.name)

def step (i : Nat) (f : Field) (before : Option α) (x : Event α) :=
  if x.object = i ∧ x.field = f then some x.value else before

def stable (f : Field) (effects : List Effect) :=
  effects.all fun e => !mayTouch f e

theorem unchanged {α : Type} {xs : List (Event α)} (ok : stable f effects = true)
    (closed : ∀ x ∈ xs, ∃ e ∈ effects, covers e x) (i : Nat) (start : Option α) :
    xs.foldl (step i f) start = start := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
    obtain ⟨e,mem,own,name⟩ := closed x (by simp)
    have ne : x.field ≠ f := by
      intro eq
      have clean := List.all_eq_true.mp ok e mem
      rcases own with a|a <;> rcases name with b|b <;>
        simp [mayTouch,a,b,eq] at clean
    simp only [List.foldl_cons,step,ne,and_false,ite_false]
    exact ih (fun y h => closed y (List.mem_cons_of_mem _ h))

theorem publicWrite (i : Nat) (f : Field) (v : α) :
    [Event.mk i f v].foldl (step i f) none ≠ none := by simp [step]

theorem unknownRejects (f : Field) (xs : List Effect) :
    stable f (⟨none,none⟩ :: xs) = false := by simp [stable,mayTouch]
#print axioms unchanged
#print axioms publicWrite
end ReaderFrame

open ReaderFrame
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let fields ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "unwritten.json")) >>= Lean.fromJson? (α := List Field))
  let effects ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "effects.json")) >>= Lean.fromJson? (α := List Effect))
  let mut lines := ""
  for f in fields do
    unless stable f effects && !stable f (⟨none,none⟩ :: effects) &&
      !stable f (⟨none,some f.name⟩ :: effects) &&
      !stable f (⟨some f.owner,none⟩ :: effects) do throw (IO.userError f.name)
    lines := lines ++ "class " ++ f.owner ++ "\n  def " ++ f.name ++ ": () -> nil\nend\n"
  IO.FS.writeFile (dir ++ "frame_only.rbs") lines
