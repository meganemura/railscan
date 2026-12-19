import ClassInputCore
namespace LeafInput
open ClassInput ClosedInput

structure Row where
  fields : List Slot
  permit : List String
  defaults : List Argument
  uploads : List String
  deriving Lean.FromJson

def accepts (r : Row) (a : Argument) :=
  r.fields.any (fun f => f.key == a.key && f.atoms.contains a.atom)

def check (r : Row) :=
  r.permit.all (fun k => if r.uploads.contains k then
    accepts r ⟨k,Attachment.upload⟩ else accepts r ⟨k,"::String"⟩) &&
  r.defaults.all (accepts r)

-- Ordinary form scalars only. File slots are independently filtered.
inductive Pass (r : Row) : Argument → Prop where
  | form : k ∈ r.permit → k ∉ r.uploads → Pass r ⟨k,"::String"⟩
  | upload : k ∈ r.permit → k ∈ r.uploads → Pass r ⟨k,Attachment.upload⟩
  | defaulted : a ∈ r.defaults → Pass r a

theorem sound (ok : check r = true) (route : Pass r a) :
    ∃ f ∈ r.fields, f.key = a.key ∧ a.atom ∈ f.atoms := by
  simp only [check,Bool.and_eq_true,List.all_eq_true] at ok
  have h : accepts r a = true := by
    cases route with
    | form m h => simpa [h] using ok.1 _ m
    | upload m h => simpa [h] using ok.1 _ m
    | defaulted m => exact ok.2 _ m
  simpa [accepts,List.any_eq_true] using h

#print axioms sound
end LeafInput
open Lean
def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List LeafInput.Row)
    | throw (IO.userError "bad rows")
  IO.println (toJson (rows.map LeafInput.check)).compress
