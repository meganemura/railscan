import Lean.Data.Json
namespace ViewYield
inductive Site where
  | tag | capture | button | labelCapture | form
  deriving Lean.FromJson

structure Path where
  site : Site
  defaultBuilder : Bool
  deriving Lean.FromJson

def tagClass := "::ActionView::Helpers::TagHelper::TagBuilder"
def formClass := "::ActionView::Helpers::FormBuilder"

-- The vector is the one passed to the original block. The block
-- installed on tag.label is distinct from the forwarded user block.
inductive Emit : Path → List String → Prop where
  | tag : Emit ⟨.tag,b⟩ [tagClass]
  | direct : Emit ⟨.capture,b⟩ []
  | content : Emit ⟨.capture,b⟩ args → Emit ⟨.button,b⟩ args
  | inner : Emit ⟨.tag,b⟩ outer → Emit ⟨.capture,b⟩ args → Emit ⟨.labelCapture,b⟩ args
  | form : Emit ⟨.form,true⟩ [formClass]
  | custom : Emit ⟨.form,false⟩ [other]

def infer (p : Path) : Option (List String) :=
  match p.site with
  | .tag => some [tagClass]
  | .capture | .button | .labelCapture => some []
  | .form => if p.defaultBuilder then some [formClass] else none

theorem exactArgs {p args expected}
    (ok : infer p = some expected) (call : Emit p args) : args = expected := by
  induction call with
  | content _ ih => exact ih ok
  | inner _ _ _ ih => exact ih ok
  | custom => simp [infer] at ok
  | _ => simpa [infer] using ok

structure Evidence where
  path : Path
  arguments : List String
  oldLine : String
  newLine : String
  lhs : String
  rhs : String
  deriving Lean.FromJson

def render (e : Evidence) (args : List String) :=
  e.lhs ++ " ?{ (" ++ String.intercalate ", " args ++ ") -> untyped } -> " ++ e.rhs

def check (e : Evidence) :=
  infer e.path == some e.arguments && e.oldLine == render e ["?"] &&
    e.newLine == render e e.arguments

theorem delivered {e : Evidence} (ok : check e = true)
    (call : Emit e.path args) :
    e.newLine = render e args ∧ e.oldLine = render e ["?"] := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
  rw [exactArgs ok.1.1 call]
  exact ⟨ok.2,ok.1.2⟩

example : Emit ⟨.labelCapture,true⟩ [] := .inner .tag .direct
example : Emit ⟨.form,false⟩ ["Other"] := .custom
#print axioms delivered
end ViewYield
open Lean ViewYield
def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List Evidence)
    | throw (IO.userError "invalid evidence")
  IO.println (toJson (rows.map check)).compress
