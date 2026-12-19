import Replay
namespace AppRBS

-- State predicates at normal return, not statements about future reads.
-- The key predicate refers to a non-null key of the declared type.
structure Result where
  model : String
  saved : Bool
  key : Bool

inductive Evolves : Bool → List Effect → Bool → Prop where
  | done : Evolves b [] b
  | keep : Evolves b es c → Evolves b (.keep :: es) c
  | invalidate : Evolves false es c → Evolves b (.invalidate :: es) c
  | unknown : Evolves any es c → Evolves b (.unknown :: es) c

theorem retained {b es c} (h : Evolves b es c) (ok : run es (some b) = some true) :
    c = true := by
  have lost (x : Option Bool) (hx : x ≠ some true) (xs : List Effect) :
      run xs x ≠ some true := by
    induction xs generalizing x with
    | nil => exact hx
    | cons a xs ih =>
      cases a with
      | keep => exact ih x hx
      | invalidate => exact ih (some false) (by decide)
      | unknown => exact ih none (by decide)
  induction h with
  | done => exact Option.some.inj ok
  | keep _ ih => exact ih ok
  | invalidate _ ih => exact ih ok
  | @unknown _ es => exact False.elim (lost none (by decide) es ok)

-- API premise instantiated separately for each normal exit. The closed
-- source link, primitive lookup, effect abstraction and coverage are
-- deliberately obligations of the caller.
def Stock (f : Factory) := f.stockStrategy ∧ f.defaultCtor ∧ f.stockNew ∧ f.traitsResolved
structure Normal (f : Factory) (initialKey : Bool) (r : Result) : Prop where
  built : Stock f → r.model = f.model
  stored : Stock f → f.saveBang → Evolves true f.suffix r.saved
  keyed : Stock f → f.saveBang → initialKey → Evolves true f.keyEffects r.key

theorem normalResult {f init m r} (api : Normal f init r) (ok : create f init = some m) :
    r.model = m ∧ r.saved ∧ r.key := by
  obtain ⟨key,ke,stored⟩ := keyed ok
  obtain ⟨a,b,c,d,e,se,model⟩ := saved stored
  have stock : Stock f := ⟨a,b,c,d⟩
  exact ⟨(api.built stock).trans model,retained (api.stored stock e) se,
    retained (api.keyed stock e key) ke⟩

-- Literal-only projection. No block, arbitrary splat, implicit coercion,
-- interpolated string, external string or unknown trait is admitted.
inductive Arg where
  | field (name : String)
  | trait (name : String)
  | external
  deriving DecidableEq

def allowed (keys traits : List String) : Arg → Bool
  | .field k => keys.contains k
  | .trait t => traits.contains t
  | .external => false

def callResult (f : Factory) (init : Bool) (keys traits : List String) (args : List Arg) :=
  if args.all (allowed keys traits) then create f init else none

theorem normalCall {f init keys traits args m r} (api : Normal f init r)
    (ok : callResult f init keys traits args = some m) :
    Arg.external ∉ args ∧ r.model = m ∧ r.saved ∧ r.key := by
  unfold callResult at ok
  split at ok
  · rename_i h
    exact ⟨fun e => Bool.noConfusion (List.all_eq_true.mp h .external e),normalResult api ok⟩
  · contradiction

def fixture (args : List Arg) :=
  callResult base true ["domain","selector","replacement"] ["github_with_selector"] args

#print axioms normalCall
end AppRBS
