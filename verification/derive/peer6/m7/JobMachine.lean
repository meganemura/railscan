import JobExit
namespace JobMachine
open JobExit RestFrame

variable {S V : Type} {w : World S V}
abbrev State (S : Type) := Plan × S

-- The machine observes only the shared state. The tail of an ordinary
-- send may start in a different shared state. No stack inspection.
inductive Move (args : List V) : State S → State S → Prop where
  | left : Move args (.branch l r,s) (l,s)
  | right : Move args (.branch l r,s) (r,s)
  | effect : Move args (.prefixEffect p,s) (p,t)
  | forward : Move args (.forward k p,s) (p,t)

inductive Done (w : World S V) (args : List V) : State S → V → Prop where
  | bare : Done w args (.bare,s) w.nilValue
  | system : w.system s v t → Done w args (.system,s) v
  | execute : w.execute s v t → Done w args (.execute,s) v

theorem hidden (w : World S V) : Hidden Move (Done w) := by
  constructor
  · intro a s t h
    cases h <;> constructor
  · intro a s v h
    cases h with
    | bare => exact .bare
    | system e => exact .system e
    | execute e => exact .execute e

theorem simulate {start : State S} (run : Run Move (Done w) args start v) :
    ∃ t, Normal w start.1 start.2 v t := by
  induction run with
  | finish e =>
    cases e with
    | bare => exact ⟨_,.bare⟩
    | system h => exact ⟨_,.system h⟩
    | execute h => exact ⟨_,.execute h⟩
  | more e _ ih =>
    obtain ⟨t,h⟩ := ih
    cases e with
    | left => exact ⟨t,.left h⟩
    | right => exact ⟨t,.right h⟩
    | effect => exact ⟨t,.effect h⟩
    | forward => exact ⟨t,.forward h⟩

theorem normalResult (api : Public w) (p : Plan) (s : S) :
    ∀ (A : V → Prop) args, (∀ x ∈ args, A x) → ∀ v,
      Run Move (Done w) args (p,s) v → ∃ k ∈ infer p, denotes w v k :=
  universal (p := p) (s := s) (start := (p,s)) api (hidden w) (fun _ run => simulate run)
#print axioms normalResult
end JobMachine
namespace JobMachine
open JobExit RestFrame

theorem realize {w : World S V} (args : List V) (e : Normal w p s v t) :
    Run Move (Done w) args (p,s) v := by
  induction e with
  | bare => exact .finish .bare
  | system h => exact .finish (.system h)
  | execute h => exact .finish (.execute h)
  | left _ ih => exact .more .left ih
  | right _ ih => exact .more .right ih
  | effect _ ih => exact .more .effect ih
  | forward _ ih => exact .more .forward ih

theorem sameOutcomes {w : World S V} :
    Run Move (Done w) args (p,s) v ↔ ∃ t, Normal w p s v t :=
  ⟨fun h => simulate h,fun ⟨_,e⟩ => realize args e⟩

#print axioms sameOutcomes
end JobMachine
