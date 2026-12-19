import Lean.Data.Json
namespace ViewFlow
-- Conditional ActionView and SQLite result semantics.
inductive Tag where
| nilV | string | int | float | user
deriving DecidableEq
open Tag

inductive Path where
| render | skip | captureLink | count | extreme | fallback | clamp
deriving DecidableEq
open Path

inductive Normal : Path → Tag → Prop
| partialView : Normal render string
| skipped : Normal skip nilV
| nonemptyBuffer : Normal captureLink string
| rows : Normal count int
| minimumOrMaximum : Normal extreme int
| empty : Normal extreme nilV
| literal : Normal fallback float
| rounded (n : Int) (xs : List Int) (h : n ∈ xs) : Normal clamp int

def bound : Path → List Tag
| render | captureLink => [string]
| skip => [nilV]
| count | clamp => [int]
| extreme => [int,nilV]
| fallback => [float]

theorem cover {p v ps} (path : p ∈ (ps : List Path)) (h : Normal p v) :
    v ∈ ps.flatMap bound := by
  apply List.mem_flatMap.mpr
  exact ⟨p,path,by cases h <;> simp [bound]⟩

-- On success an ordinary positional sort returns a permutation.
theorem median {xs : List Int} (sorted : List Int)
    (perm : sorted.Perm xs) (three : xs.length = 3) :
    ∃ n, sorted[1]? = some n ∧ Normal clamp int ∧ n ∈ xs := by
  have hl : 1 < sorted.length := by rw [perm.length_eq,three]; decide
  have hm := perm.mem_iff.mp (List.getElem_mem hl)
  exact ⟨_,List.getElem?_eq_getElem hl,.rounded _ _ hm,hm⟩

-- An actual successful intensity call must produce one of these two exits.
inductive Intensity : Option Int → Option Int → Tag → Prop
| early {lo hi : Option Int} (guarded : lo = none ∨ hi = none ∨ hi = lo) :
    Intensity lo hi float
| normal {lo hi activity rounded n : Int} {inner outer : List Int}
    (neq : hi ≠ lo) (a : inner.Perm [lo,activity,hi])
    (b : outer.Perm [0,rounded,100]) (returned : outer[1]? = some n) :
    Intensity (some lo) (some hi) int

theorem intensity {lo hi v} (h : Intensity lo hi v) :
    v ∈ [fallback,clamp].flatMap bound := by
  cases h with
  | early _ => exact cover (p := fallback) (by simp) .literal
  | normal _ a b _ =>
    obtain ⟨_,_,cl,_⟩ := median _ b rfl
    exact cover (p := clamp) (by simp) cl

def spelling : Tag → String
| nilV => "nil"
| int => "::Integer"
| float => "::Float"
| string => "::String"
| user => "::User"

def unionT (ts : List Tag) : String :=
  String.intercalate " | " (ts.eraseDups.map spelling)

def resultT (ps : List Path) := unionT (ps.flatMap bound)
def viewer := unionT [user,nilV]
def shown := spelling user
def endpoints := resultT [extreme]
def plans : List (Nat × List String) :=
  [(315,[shown,viewer,resultT [render,skip]]),
   (364,[viewer,shown,resultT [captureLink]]),
   (367,[viewer,shown,resultT [captureLink]]),
   (351,["[ " ++ endpoints ++ ", " ++ endpoints ++ " ]"]),
   (353,[resultT [count]]),
   (356,[endpoints,endpoints,resultT [fallback,clamp]])]
end ViewFlow
#print axioms ViewFlow.intensity
#print axioms ViewFlow.cover
#print axioms ViewFlow.median
def main : IO Unit := IO.println (Lean.toJson ViewFlow.plans).compress
