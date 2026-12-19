import Lean.Data.Json
namespace Checkbox

structure Branch where
  input : String
  output : String
  deriving Lean.FromJson

def check (b : Branch) :=
  (b.input == "0" || b.input == "1") && b.output == b.input

-- Normal attribute set writes preserve the raw argument; subsequent
-- reads may use a cached cast or cast the last write lazily.
def cast (s : String) : Option Bool :=
  if s == "0" then some false else if s == "1" then some true else none

inductive Write : String → String → Option Bool → Prop where
  | store : Write s s (cast s)

theorem result (ok : check b = true) (h : Write b.input v observed) :
    v = b.output ∧ observed = some (v == "1") := by
  simp only [check,Bool.and_eq_true,Bool.or_eq_true,beq_iff_eq] at ok
  cases h
  refine ⟨ok.2.symm,?_⟩
  rcases ok.1 with z|o
  · simp [z,cast]
  · simp [o,cast]

def latest (start : Option Bool) (xs : List String) :=
  xs.foldl (fun _ s => cast s) start

theorem lastWrite (ok : check b = true) (prior : List String) (start : Option Bool) :
    latest start (prior ++ [b.input]) = some (b.output == "1") := by
  have h := result ok Write.store
  simp only [latest,List.foldl_append,List.foldl_cons,List.foldl_nil]
  exact h.2.trans (by rw [h.1])

#print axioms lastWrite
end Checkbox
open Lean
def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List Checkbox.Branch)
    | throw (IO.userError "invalid routes")
  IO.println (toJson (rows.map Checkbox.check)).compress
