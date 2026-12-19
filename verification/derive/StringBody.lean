import Lean.Data.Json
namespace StringBody

-- The permitted Ruby fragments can return to the interpolation, or
-- raise. A direct return from this method is a separate outcome.
inductive Result where
  | text | raised | escaped

inductive Run : List String → Result → Prop where
  | endText : Run [] .text
  | append {rest result} : Run rest result → Run ("literal" :: rest) result
  | formatted {rest result} : Run rest result → Run ("expression" :: rest) result
  | failed {rest} : Run ("expression" :: rest) .raised
  | escape {rest} : Run ("return" :: rest) .escaped

def eligible (parts : List String) :=
  parts.all fun p => p == "literal" || p == "expression"

theorem bound {parts result} (run : Run parts result)
    (ok : eligible parts = true) (normal : result ≠ .raised) : result = .text := by
  induction run with
  | endText => rfl
  | append _ ih | formatted _ ih =>
    apply ih _ normal
    simpa [eligible] using ok
  | failed => contradiction
  | escape => simp [eligible] at ok

theorem notTotal : eligible ["expression"] = true ∧ Run ["expression"] .raised :=
  ⟨rfl, .failed⟩

#print axioms bound
#print axioms notTotal
end StringBody
open Lean StringBody
def main (args : List String) : IO Unit := do
  let [file] := args | throw (IO.userError "expected fragments")
  let rows ← IO.ofExcept (fromJson? (α := List (List String)) (← IO.ofExcept (Json.parse (← IO.FS.readFile file))))
  IO.println (toJson (rows.map eligible)).compress
