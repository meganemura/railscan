import Lean.Data.Json
namespace Omitted
structure Contract where
  mayOmit : Bool
  readerNullable : Bool
  fieldOptional : Bool
  deriving Lean.FromJson

-- Domain: a supplied String or an omitted optional String defaulting to nil.
def accepts (c : Contract) (arg : Option String) := arg.isSome || c.mayOmit
def check (c : Contract) := !c.mayOmit || (c.readerNullable && c.fieldOptional)

-- Assumes ordinary ivar read with no intervening write and Hash#compact.
def project (code : String) (desc : Option String) : List (String × String) :=
  ("error", code) :: (desc.map fun s => ("error_description", s)).toList
def fits (c : Contract) (code : String) (arg : Option String) : Prop :=
  (arg.isSome = true ∨ c.readerNullable = true) ∧
  ("error",code) ∈ project code arg ∧
  ((∃ s, ("error_description",s) ∈ project code arg) ∨ c.fieldOptional = true)

theorem iffSound (c : Contract) :
    check c = true ↔ ∀ code arg, accepts c arg = true → fits c code arg := by
  constructor
  · intro h code arg ok
    cases arg with
    | none =>
      simp [accepts] at ok
      simpa [fits,project] using (show c.readerNullable = true ∧ c.fieldOptional = true from by
        simpa [check,ok] using h)
    | some s => simp [fits,project]
  · intro all
    cases eq : c.mayOmit with
    | false => simp [check,eq]
    | true =>
      have h := all "" none (by simp [accepts,eq])
      simpa [check,eq,fits,project] using h

example : ¬ fits ⟨true,false,false⟩ "invalid" none := by simp [fits]
#print axioms iffSound
end Omitted

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cs ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Omitted.Contract))
  IO.println (Lean.toJson (cs.map Omitted.check)).compress
