import Lean.Data.Json
namespace CountState

inductive Effect
| keep | mergeFlat | mergeGrouped | escape
  deriving Lean.FromJson, Lean.ToJson, DecidableEq

-- May-execute effects. Repeated visits, skipped branches and any order are allowed.
inductive Reach (ops : List Effect) : Bool → Prop
| base : Reach ops false
| skip {g} : Reach ops g → Reach ops g
| unchanged {g e} : Reach ops g → e ∈ ops → e = .keep ∨ e = .mergeFlat → Reach ops g
| group {g e} : Reach ops g → e ∈ ops → e = .escape ∨ e = .mergeGrouped → Reach ops true

def flat (ops : List Effect) := ops.all fun e => decide (e = .keep ∨ e = .mergeFlat)

theorem remainsFlat {ops g} (h : flat ops = true) (path : Reach ops g) : g = false := by
  simp [flat] at h
  induction path with
  | base => rfl
  | skip _ ih => exact ih
  | unchanged _ _ _ ih => exact ih
  | group _ mem op _ =>
    rcases h _ mem with rfl|rfl <;> simp at op

inductive Count
| integer | grouped | external
  deriving DecidableEq

def aggregate (g : Bool) : Count := if g then .grouped else .integer
def normalize : Count → Count
| .grouped => .integer
| v => v

-- Boundaries at which results_count may return normally. The guarded
-- intermediate hash is not observable under the no-reentry premise.
inductive Visible (initial : Count) (ops : List Effect) : Count → Prop
| seed : Visible initial ops initial
| invalid : Visible initial ops .integer
| comments (grouped : Bool) : Visible initial ops (normalize (aggregate grouped))
| stories {g} : Reach ops g → Visible initial ops (aggregate g)

theorem countBound {ops v} (h : flat ops = true) (w : Visible .integer ops v) :
    v = .integer := by
  cases w with
  | seed | invalid => rfl
  | comments b => cases b <;> rfl
  | stories path => rw [remainsFlat h path]; rfl

example : Visible .external [] .external := .seed
example : Visible .integer [.mergeGrouped] .grouped :=
  .stories (g := true) (.group .base (by simp : Effect.mergeGrouped ∈ [Effect.mergeGrouped]) (.inr rfl))

structure Plan where
  deps : List String
  ops : List Effect
  deriving Lean.FromJson

def accept (cut : List String) (p : Plan) :=
  flat p.ops && p.deps.all fun k => !cut.contains k

theorem accepted {p cut} (h : accept cut p = true) :
    (∀ k ∈ p.deps, k ∉ cut) ∧ ∀ v, Visible .integer p.ops v → v = .integer := by
  simp only [accept,Bool.and_eq_true] at h
  exact ⟨by simpa using h.2,fun _ path => countBound h.1 path⟩
#print axioms accepted
#print axioms remainsFlat
end CountState
open Lean CountState
def main (args : List String) : IO Unit := do
  let path :: cut := args | throw (IO.userError "plans")
  let plans ← IO.ofExcept (fromJson? (α := List Plan) (← IO.ofExcept (Json.parse (← IO.FS.readFile path))))
  IO.println (toJson (plans.map (accept cut))).compress
