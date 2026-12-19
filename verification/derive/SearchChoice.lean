import Lean.Data.Json
namespace SearchChoice
structure Rule where
  allowed : List String
  fallback : String
deriving Lean.FromJson

def select (r : Rule) (input : Option String) :=
  match input with
  | some s => if s ∈ r.allowed then s else r.fallback
  | none => r.fallback

def choices (r : Rule) := (r.allowed ++ [r.fallback]).eraseDups

theorem exactRange {r v} : v ∈ choices r ↔ ∃ x, select r x = v := by
  simp only [choices,List.mem_eraseDups,List.mem_append,List.mem_singleton]
  constructor
  · rintro (h | rfl)
    · exact ⟨some v,by simp [select,h]⟩
    · exact ⟨none,rfl⟩
  · rintro ⟨_|x,rfl⟩
    · exact Or.inr rfl
    · simp only [select]
      split <;> simp_all

-- Input parse trees are restricted by the title production.
inductive Word where
  | term | shortword
inductive Title where
  | plain (word : Word)
  | quoted (words : List Word)
def key : Title → String
  | .plain .term => "term"
  | .plain .shortword => "shortword"
  | .quoted _ => "quoted"
theorem covered (t : Title) : key t ∈ ["term","shortword","quoted"] := by
  cases t with
  | plain w => cases w <;> simp [key]
  | quoted => simp [key]
end SearchChoice
#print axioms SearchChoice.exactRange
#print axioms SearchChoice.covered
open Lean SearchChoice
def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let .ok rs := Json.parse raw >>= fromJson? (α := List Rule)
    | throw (IO.userError "bad choice")
  IO.println (toJson (rs.map choices)).compress
