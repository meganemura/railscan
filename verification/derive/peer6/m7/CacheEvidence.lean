import CacheCut
import SearchExit
namespace CacheEvidence
open SearchExit RelationPath OwnerEffects Bundle

def row (ts : List String) : Member :=
  ⟨"::Search","results",["() -> (" ++ String.intercalate " | " ts ++ ")"]⟩

def permitted (ts : List String) : Option Result → Prop
  | none => False
  | some v => rbs v ∈ ts

variable {S : Type} {send : Send S Result} {q : S → Result}
  {left : Option Result → Prop} {rhs : Option Result → Option Result → Prop}

theorem projected {s : Scenario}
    (graph : respects s.nodes links s.taint = true)
    (output : ClosureFilter.accepted s.nodes orig s.actual = true)
    (member : row ts ∈ s.actual)
    (field : ("results","@results") ∈ links) (call : ("results","perform!") ∈ links)
    (api : Contracts send) (bang : Bang send q)
    (generated : emit f .results = some ts)
    (history : "@results" ∉ s.taint → ∀ v, left (some v) → ∃ n, Trace send q n (some v))
    (worker : "perform!" ∉ s.taint → left none → ∀ y, rhs none y →
      ∃ v, y = some v ∧ Exit send q .perform v)
    (run : NormalUnion.Exit Option.isSome left rhs y) : permitted ts y := by
  apply CacheCut.survives graph output member rfl rfl field call (permitted ts) _ _ run
  · intro live x h t
    cases x with
    | none => contradiction
    | some v =>
      obtain ⟨_,past⟩ := history live v h
      exact permits api bang (cacheOrigin past v rfl) generated
  · intro live x h t z r
    cases x with
    | some => contradiction
    | none =>
      obtain ⟨v,rfl,exit⟩ := worker live h z r
      exact permits api bang (.miss exit) generated
#print axioms projected
end CacheEvidence

open CacheEvidence SearchExit OwnerEffects
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let facts ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "search_exits.json")) >>= Lean.fromJson? (α := List Facts))
  let suite ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "extended_effects.json")) >>= Lean.fromJson? (α := Suite))
  let orig ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "extended_members.json")) >>= Lean.fromJson? (α := Input))
  let f :: negatives := facts | throw (IO.userError "no facts")
  let some ts := emit f .results | throw (IO.userError "no contract")
  let links := suite.calls ++ suite.reads ++ suite.writes
  unless negatives.length == 8 && negatives.all (fun n => (emit n .results).isNone) &&
    links.contains ("results","@results") && links.contains ("results","perform!") &&
    suite.cases.length == 35 && orig.output.contains (row ts) do throw (IO.userError "inventory")
  let mut hits := 0
  for s in suite.cases do
    unless respects s.nodes links s.taint && ClosureFilter.accepted s.nodes orig.output s.actual do
      throw (IO.userError s.name)
    if s.actual.contains (row ts) then
      hits := hits+1
      for arm in ts do
        let changed := s.actual.map fun m => if m = row ts then row [arm] else m
        if ClosureFilter.accepted s.nodes orig.output changed then throw (IO.userError "missing arm")
    else
      if ClosureFilter.accepted s.nodes orig.output (row ts :: s.actual) then throw (IO.userError "extra")
  unless hits == 7 do throw (IO.userError "projection")
  IO.println (hits,ts)
