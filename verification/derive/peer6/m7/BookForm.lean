import AttachmentCore
import CheckboxCore
import ClosedInputCore
namespace BookForm

structure Evidence where
  form : ClosedInput.Packet
  allowed : List String
  attachment : Attachment.Contract
  boxes : List Checkbox.Branch
  parameter : String
  result : String
  deriving Lean.FromJson

def fields := ["theme","cover","title","subtitle","author","everyone_access"]

def check (e : Evidence) :=
  ClosedInput.accepts e.form && e.form.evidence.owner == "::Book" &&
  Attachment.check e.attachment && (e.boxes.all Checkbox.check && e.boxes.map Checkbox.Branch.input == ["0","1"]) &&
  e.parameter == "::ActionController::Parameters" && e.result == "::Book & ::Book::_Unsaved" &&
  fields.all (fun k => e.allowed.contains k)

-- A normal form submission contains only model-scoped controls.
-- Top-level controls do not contribute to the nested record.
inductive Control (e : Evidence) : String → String → Prop where
  | scalar : a ∈ e.form.args → Control e a.key a.atom
  | upload : Control e "cover" Attachment.upload
  | checkbox : b ∈ e.boxes → Control e "everyone_access" b.input

def Supported (e : Evidence) (key tag : String) :=
  (∃ t, ⟨key,t⟩ ∈ e.form.evidence.decoded ∧ ClosedInput.has tag t) ∨
  (key = "cover" ∧ tag ∈ e.attachment.input) ∨
  (key = "everyone_access" ∧ ∃ b ∈ e.boxes, b.input = tag ∧
    b.output = tag ∧ Checkbox.cast tag = some (tag == "1"))

theorem route {e : Evidence} (ok : check e = true) (c : Control e key tag) :
    Supported e key tag := by
  simp only [check,Bool.and_eq_true,List.all_eq_true] at ok
  cases c with
  | scalar h =>
    left
    exact ClosedInput.within ok.1.1.1.1.1.1 _ _ (List.mem_map.mpr ⟨_,h,rfl⟩)
  | upload =>
    have a := ok.1.1.1.1.2
    simp only [Attachment.check,Bool.and_eq_true,beq_iff_eq] at a
    exact Or.inr (Or.inl ⟨rfl,by simp [a.1.2]⟩)
  | checkbox m =>
    have b := Checkbox.result (ok.1.1.1.2.1 _ m) Checkbox.Write.store
    exact Or.inr (Or.inr ⟨rfl,_,m,rfl,b.1.symm,b.2⟩)

theorem filtered {input output final : List (String × String)} {e : Evidence} (ok : check e = true)
    (normal : ∀ p ∈ input, p.1 ≠ "cover" → Control e p.1 p.2)
    (permit : ∀ p ∈ output, p ∈ input ∧ p.1 ∈ e.allowed)
    (uploadOnly : ∀ p ∈ final, p ∈ output ∧ (p.1 = "cover" → p.2 = Attachment.upload)) :
    ∀ p ∈ final, Supported e p.1 p.2 :=
  by
    intro p m
    apply route ok
    by_cases c : p.1 = "cover"
    · rw [c,(uploadOnly p m).2 c]
      exact .upload
    · exact normal p (permit p (uploadOnly p m).1).1 c

#print axioms filtered
end BookForm
open Lean
def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List BookForm.Evidence)
    | throw (IO.userError "invalid form")
  IO.println (toJson (rows.map BookForm.check)).compress
