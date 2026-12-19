import CacheSequence
namespace CacheNested
open SearchExit RelationPath OwnerEffects CacheEvidence CacheSequence
variable {S : Type} {send : Send S Result} {q : S → Result}

-- The list records completed normal calls in completion order.
inductive Runs (send : Send S Result) (q : S → Result) :
    Option Result → List Result → Option Result → Prop where
  | done : Runs send q x [] x
  | hit : Runs send q (some v) [v] (some v)
  | effect : Event send q x y → Runs send q x [] y
  | seq : Runs send q x xs y → Runs send q y ys z → Runs send q x (xs ++ ys) z
  | finish : Runs send q none xs y → Exit send q .perform v →
      Runs send q none (xs ++ [v]) (some v)

theorem append (a : Calls send q x xs y) (b : Calls send q y ys z) :
    Calls send q x (xs ++ ys) z := by
  induction a with
  | done => exact b
  | other ev _ ih => exact .other ev (ih b)
  | read r _ ih => exact .read r (ih b)

-- A ghost clear has no observer before the immediate fill.
theorem simulate (r : Runs send q x xs z) : Calls send q x xs z := by
  induction r with
  | done => exact .done
  | hit => exact .read .hit .done
  | effect e => exact .other e .done
  | seq _ _ ih jh => exact append ih jh
  | finish _ e ih => exact append ih (.other .clear (.read (.miss e) .done))

theorem nested {s : Scenario}
    (graph : respects s.nodes links s.taint = true)
    (output : ClosureFilter.accepted s.nodes orig s.actual = true)
    (member : row ts ∈ s.actual)
    (field : ("results","@results") ∈ links) (call : ("results","perform!") ∈ links)
    (api : Contracts send) (bang : Bang send q) (generated : emit f .results = some ts)
    (runs : Runs send q none vs z) :
    (∀ v ∈ vs, rbs v ∈ ts) ∧ ∃ m, Trace send q m z :=
  sequence graph output member field call api bang generated (simulate runs) .fresh

inductive Outcome where
  | returned (v : Result)
  | raised
  deriving DecidableEq

inductive Complete (send : Send S Result) (q : S → Result) :
    Option Result → List Result → Outcome → Option Result → Prop where
  | hit : Complete send q (some v) [] (.returned v) (some v)
  | normal : Runs send q none xs y → Exit send q .perform v →
      Complete send q none xs (.returned v) (some v)
  | raise : Runs send q none xs y → Complete send q none xs .raised y

def values : Outcome → List Result
  | .returned v => [v]
  | .raised => []

theorem flatten (h : Complete send q x xs out z) :
    Runs send q x (xs ++ values out) z := by
  cases h with
  | hit => exact .hit
  | normal inside e => exact .finish inside e
  | raise inside => simpa [values] using inside

theorem noRollback (inner : Exit send q .perform v) :
    Complete send q none [v] .raised (some v) ∧
    values .raised = [] := ⟨.raise (.finish .done inner),rfl⟩

theorem lastStore (inner : Exit send q .perform v) (outer : Exit send q .perform w) :
    Complete send q none [v] (.returned w) (some w) :=
  .normal (.finish .done inner) outer

#print axioms flatten
#print axioms noRollback
#print axioms lastStore
#print axioms simulate
#print axioms nested
end CacheNested

namespace CacheNested
open SearchExit RelationPath OwnerEffects CacheEvidence
variable {S : Type} {send : Send S Result} {q : S → Result}

theorem afterException {s : Scenario}
    (graph : respects s.nodes links s.taint = true)
    (output : ClosureFilter.accepted s.nodes orig s.actual = true)
    (member : row ts ∈ s.actual)
    (field : ("results","@results") ∈ links) (call : ("results","perform!") ∈ links)
    (api : Contracts send) (bang : Bang send q) (generated : emit f .results = some ts)
    (failed : Complete send q none xs .raised z)
    (next : Complete send q z ys (.returned v) final) :
    rbs v ∈ ts ∧ final = some v ∧ ∀ w ∈ xs ++ ys, rbs w ∈ ts := by
  have combined := Runs.seq (flatten failed) (flatten next)
  have h := (nested graph output member field call api bang generated combined).1
  simp [values] at h
  refine ⟨?_,?_,?_⟩
  · exact h _ (by simp)
  · cases next <;> rfl
  · intro w hw
    exact h _ (by simp at hw; grind)
#print axioms afterException
end CacheNested

namespace CacheNested
open SearchExit RelationPath CacheEvidence
variable {S : Type} {send : Send S Result} {q : S → Result}

-- An arbitrary callback can leave an occupied cache without a valid trace.
theorem resumedCriterion (api : Contracts send) (bang : Bang send q)
    (generated : emit f .results = some ts) (z : Option Result) :
    (∀ ys v final, Complete send q z ys (.returned v) final → rbs v ∈ ts) ↔
    (∀ v, z = some v → rbs v ∈ ts) := by
  constructor
  · intro h v eq
    subst z
    exact h [] _ _ .hit
  · intro h ys v final r
    cases r with
    | hit => exact h _ rfl
    | normal _ e => exact permits api bang (.miss e) generated

theorem poisoned (api : Contracts send) (bang : Bang send q)
    (generated : emit f .results = some ts) :
    ¬(∀ ys v final, Complete send q (some (.array .story)) ys (.returned v) final →
      rbs v ∈ ts) := by
  intro h
  have bad := (resumedCriterion api bang generated _).mp h (.array .story) rfl
  unfold emit at generated
  split at generated
  · cases generated
    exact (by decide : rbs (.array .story) ∉ returns .results) bad
  · contradiction
#print axioms resumedCriterion
#print axioms poisoned
end CacheNested
