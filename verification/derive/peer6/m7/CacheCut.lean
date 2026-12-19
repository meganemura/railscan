import ExtendedCuts
import NormalUnion
namespace CacheCut
open NormalUnion OwnerEffects Bundle

variable {V : Type} {truth : V → Bool} {left : V → Prop} {rhs : V → V → Prop}

theorem survives {m : Member} {s : Scenario}
    (v : respects s.nodes links s.taint = true)
    (c : ClosureFilter.accepted s.nodes orig s.actual = true)
    (row : m ∈ s.actual) (owner : m.owner = "::Search") (name : m.name = "results")
    (field : ("results","@results") ∈ links) (call : ("results","perform!") ∈ links)
    (p : V → Prop)
    (lhs : "@results" ∉ s.taint → ∀ x, left x → truth x = true → p x)
    (right : "perform!" ∉ s.taint → ∀ x, left x → truth x = false → ∀ y, rhs x y → p y)
    (run : Exit truth left rhs y) : p y := by
  have live : ∀ d, Reaches links "results" d → d ∉ s.taint := by
    rw [← name]
    exact fun _ path => outputSafe v c row owner path
  exact (discardCriterion p (lhs (live _ (.step field .here)))).mpr
    (right (live _ (.step call .here))) y run
#print axioms survives
end CacheCut

open OwnerEffects Bundle
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let suite ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "extended_effects.json")) >>= Lean.fromJson? (α := Suite))
  let orig ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "extended_members.json")) >>= Lean.fromJson? (α := Input))
  let links := suite.calls ++ suite.reads ++ suite.writes
  let row : Member := ⟨"::Search","results",["() -> (::ActiveRecord::Relation | ::Array[::Topic])"]⟩
  unless suite.calls.contains ("results","perform!") && suite.reads.contains ("results","@results") &&
    orig.output.contains row && suite.cases.length == 35 do throw (IO.userError "binding")
  let mut kept := 0
  for s in suite.cases do
    unless respects s.nodes links s.taint && ClosureFilter.accepted s.nodes orig.output s.actual do
      throw (IO.userError s.name)
    if s.actual.contains row then
      if s.taint.contains "perform!" || s.taint.contains "@results" then throw (IO.userError "unknown")
      kept := kept+1
  IO.println kept
