import Lean.Data.Json
open Lean
namespace BlockCreate
structure Row where
  basename : List String
  binmode : String
  file : String
  blockResult : String
  callResult : String
  deriving FromJson

def check (r : Row) :=
  r.basename == ["::String","::String"] && r.binmode == "bool" &&
  r.file == "::File" && r.blockResult == "A" && r.callResult == r.blockResult

-- Only ordinary block exits followed by normal cleanup can use this rule.
structure Sem (S V : Type) where
  openFile : S → V → S → Prop
  block : S → V → V → S → Prop
  cleanup : S → V → S → Prop
  has : S → V → String → Prop

inductive Run (m : Sem S V) : S → V → S → Prop where
  | normal : m.openFile s f u → m.block u f x w → m.cleanup w f t → Run m s x t

theorem result {S V : Type} {s t : S} {x : V} {m : Sem S V} {P : S → V → Prop}
    (ok : check r = true)
    (opened : ∀ s f u, m.openFile s f u → m.has u f "::File")
    (contract : ∀ u f x w, m.has u f r.file → m.block u f x w → P w x)
    (stable : ∀ w f t x, m.cleanup w f t → P w x → P t x)
    (run : Run m s x t) : P t x := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
  cases run with
  | normal op b c =>
    apply stable _ _ _ _ c
    apply contract _ _ _ _ _ b
    rw [ok.1.1.2]
    exact opened _ _ _ op

def closes : Sem Bool Unit where
  openFile _ _ u := u = true
  block u _ _ w := u = w
  cleanup _ _ t := t = false
  has _ _ ty := ty = "::File"

def isOpen (s : Bool) (_ : Unit) := s = true

theorem notOpen : Run closes false () false ∧ ¬ isOpen false () :=
  ⟨.normal (f := ()) (u := true) (w := true) rfl rfl rfl, by simp [isOpen]⟩
#print axioms result
#print axioms notOpen
end BlockCreate

def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List BlockCreate.Row)
    | throw (IO.userError "bad rows")
  IO.println (toJson (rows.map BlockCreate.check)).compress
