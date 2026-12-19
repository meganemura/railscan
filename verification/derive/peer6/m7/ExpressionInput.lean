import ModelKeywordsCore
namespace ExpressionInput

inductive Value where
  | text | null | strings (items : List Bool) | other
  deriving Lean.FromJson
abbrev Record := List (Bool × Value)

def payload : Value → Bool
  | .text => true
  | .strings items => items.all id
  | _ => false

def nested (records : List Record) :=
  records.all fun row => row.all fun pair => pair.1 && payload pair.2

def valid : Value → Prop
  | .text => True
  | .strings items => ∀ b ∈ items, b = true
  | _ => False

theorem provider (ok : nested rs = true) (row : r ∈ rs) (pair : (k,v) ∈ r) :
    k = true ∧ valid v := by
  simp only [nested,List.all_eq_true,Bool.and_eq_true] at ok
  have q := ok _ row _ pair
  cases v <;> simp_all [payload,valid]

structure Doc where
  sectionCase : Bool
  body : String
  theme : String
  deriving Lean.FromJson

structure Bundle where
  docs : List Doc
  page : List ClassInput.Slot
  sectionCase : List ClassInput.Slot
  callers : List String
  records : List Record
  recordType : String
  name : String
  deriving Lean.FromJson

def projection (b : Bundle) (d : Doc) : ModelKeywords.Row :=
  if d.sectionCase then
    ⟨[⟨"body",d.body⟩,⟨"theme",d.theme⟩],b.sectionCase⟩
  else ⟨[⟨"body",d.body⟩],b.page⟩

def check (b : Bundle) :=
  !b.docs.isEmpty && !b.callers.isEmpty && !b.records.isEmpty &&
  b.name == "::String" &&
  b.recordType == "::Array[::Hash[::String, ::String | ::Array[::String]]]" &&
  nested b.records &&
  b.callers.all (fun s => ModelKeywords.check ⟨[⟨"body",s⟩],b.page⟩) &&
  b.docs.all (fun d => ModelKeywords.check (projection b d))

theorem document (h : check b = true) (m : d ∈ b.docs) (arg : a ∈ (projection b d).args) :
    ∃ slot ∈ (projection b d).slots, slot.key = a.key ∧ a.atom ∈ slot.atoms := by
  simp only [check,Bool.and_eq_true,List.all_eq_true] at h
  exact (ModelKeywords.exactInput (h.2 d m) arg).2

theorem localValue (h : check b = true) (m : s ∈ b.callers) :
    ∃ slot ∈ b.page, slot.key = "body" ∧ s ∈ slot.atoms := by
  simp only [check,Bool.and_eq_true,List.all_eq_true] at h
  exact (ModelKeywords.exactInput (h.1.2 s m) (a:=⟨"body",s⟩) (by simp)).2
#print axioms provider
#print axioms document
#print axioms localValue
end ExpressionInput
open Lean
def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List ExpressionInput.Bundle)
    | throw (IO.userError "bad bundles")
  IO.println (toJson (rows.map ExpressionInput.check)).compress
