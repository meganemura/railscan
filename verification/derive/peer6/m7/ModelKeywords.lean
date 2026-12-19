import ClassInputCore
namespace ModelKeywords
open ClassInput ClosedInput

structure Row where
  args : List Argument
  slots : List Slot
  deriving Lean.FromJson

def check (r : Row) :=
  decide (r.args.map Argument.key).Nodup &&
  r.args.all (fun a => ["::String","nil"].contains a.atom) && fits r.slots r.args

theorem exactInput (ok : check r = true) (m : a ∈ r.args) :
    (a.atom = "::String" ∨ a.atom = "nil") ∧
    ∃ slot ∈ r.slots, slot.key = a.key ∧ a.atom ∈ slot.atoms := by
  simp only [check,Bool.and_eq_true,List.all_eq_true,List.contains_iff_mem,
    fits,List.any_eq_true,beq_iff_eq] at ok
  exact ⟨by simpa using ok.1.2 a m,ok.2 a m⟩

-- A generated body writer ending in an ordinary assignment returns
-- the argument even if the inner setter returns some other value.
inductive SetBody (put : V → S → V → S → Prop) : V → S → V → S → Prop where
  | done : put arg s ignored t → SetBody put arg s arg t

theorem identity (run : SetBody put arg s v t) : v = arg := by cases run; rfl
#print axioms exactInput
#print axioms identity
end ModelKeywords
open Lean
def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List ModelKeywords.Row)
    | throw (IO.userError "invalid arguments")
  IO.println (toJson (rows.map ModelKeywords.check)).compress
