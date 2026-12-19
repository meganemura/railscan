import Lean.Data.Json
open Lean
namespace StringSequence
inductive Init where
  | literal (xs : List String)
  | range (lo hi : String)
  | plus (l r : Init)
  | minus (l r : Init)
  deriving FromJson

def run (expand : String → String → List String) : Init → List Json
  | .literal xs => xs.map Json.str
  | .range a b => (expand a b).map Json.str
  | .plus l r => run expand l ++ run expand r
  | .minus l r => (run expand l).filter fun x => !(run expand r).contains x

def Strings (xs : List Json) := ∀ x ∈ xs, ∃ s, x = Json.str s

theorem initial (expand : String → String → List String) (e : Init) :
    Strings (run expand e) := by
  induction e with
  | literal | range =>
    intro x hx
    rw [run] at hx
    obtain ⟨s,_,rfl⟩ := List.mem_map.mp hx
    exact ⟨s,rfl⟩
  | plus l r hl hr =>
    intro x hx
    rw [run,List.mem_append] at hx
    exact hx.elim (hl x) (hr x)
  | minus l r hl _ =>
    intro x hx
    rw [run] at hx
    exact hl x (List.mem_filter.mp hx).1

-- A trace for one object, including all alias writes. Reordering and deletion
-- are arbitrary. Fresh entries must be strings, so gap writes do not qualify.
inductive Trace : List Json → List Json → Prop where
  | start : Trace xs xs
  | step : Trace xs ys → (∀ x ∈ zs, x ∈ ys ∨ ∃ s, x = Json.str s) → Trace xs zs

structure Row where
  key : String
  expr : Init
  retained : Bool
  deriving FromJson

def check (r : Row) (d : String × String) :=
  r.retained && r.key == d.1 && d.2 == "::Array[::String]"

theorem stable (h : Trace xs ys) (start : Strings xs) : Strings ys := by
  induction h with
  | start => exact start
  | step _ next ih => exact fun x hx => (next x hx).elim (ih x) id

theorem checked (expand : String → String → List String) (ok : check r d = true)
    (writes : r.retained = true → Trace (run expand r.expr) ys) :
    r.key = d.1 ∧ d.2 = "::Array[::String]" ∧ Strings ys := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
  exact ⟨ok.1.2,ok.2,stable (writes ok.1.1) (initial expand r.expr)⟩

example : ¬ Trace [] [Json.null,Json.str "x"] := by
  intro h
  have ok := stable h (by simp [Strings]) .null (by simp)
  simp at ok
#print axioms checked
end StringSequence
def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson?
    (α := List (StringSequence.Row × (String × String))))
  IO.println (Lean.toJson (cases.map fun (r,d) => StringSequence.check r d)).compress
