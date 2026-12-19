import TopicTake
open TopicTake
namespace TopicRoute

inductive Dependency where
  | query | updateMoved | action | construct
  deriving DecidableEq, Lean.FromJson, Lean.ToJson

inductive Route where
  | headline | empty | subhead | detach
  deriving Lean.FromJson, Lean.ToJson

def requires : Route → List Dependency
  | .headline => [.query,.updateMoved,.action]
  | .empty => [.query,.action]
  | .subhead => [.action]
  | .detach => [.construct]

variable {S : Type} {step : Dependency → S → S → Prop}
inductive Path (step : Dependency → S → S → Prop) : Route → S → S → Prop
  | headline : step .query s a → Intervening (step .updateMoved) a b →
      step .action b t → Path step .headline s t
  | empty : step .query s a → step .action a t → Path step .empty s t
  | subhead : step .action s t → Path step .subhead s t
  | detach : step .construct s t → Path step .detach s t

def Starts (topic : S → Ref) (s : S) : Route → Prop
  | .headline | .empty => topic s ≠ none
  | .subhead | .detach => Subhead (topic s) true

def Stable (topic : S → Ref) (f : S → S → Prop) :=
  ∀ i j, f i j → topic i ≠ none → topic j ≠ none

theorem beforeTake {topic : S → Ref}
    (path : Path step r s t) (init : Starts topic s r)
    (deps : ∀ d ∈ requires r, Stable topic (step d)) : topic t ≠ none := by
  cases path with
  | headline q moved finish =>
    have a := deps .query (by simp [requires]) _ _ q init
    apply deps .action (by simp [requires]) _ _ finish
    have stable := deps .updateMoved (by simp [requires])
    clear finish q
    induction moved with
    | refl => exact a
    | more _ edge ih => exact stable _ _ edge ih
  | empty q finish =>
    exact deps .action (by simp [requires]) _ _ finish
      (deps .query (by simp [requires]) _ _ q init)
  | subhead h =>
    exact deps .action (by simp [requires]) _ _ h (guarded (.mergeOther init))
  | detach h =>
    exact deps .construct (by simp [requires]) _ _ h (guarded (.unmerge init))

theorem localType {topic : S → Ref} (path : Path step r s t)
    (init : Starts topic s r) (deps : ∀ d ∈ requires r, Stable topic (step d))
    (call : Take topic work clean t v u) : v ≠ none := by
  cases call
  exact beforeTake path init deps

#print axioms localType
end TopicRoute

open TopicRoute
def main : IO Unit := do
  for r in [Route.headline,.empty,.subhead,.detach] do
    IO.println (Lean.toJson (r,requires r)).compress
