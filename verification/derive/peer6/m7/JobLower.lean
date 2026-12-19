import JobCleanup
open JobExit
namespace JobLower

-- Only terminal and control-effect distinctions in the admitted slice.
inductive Body where
  | raiseError | systemBang | query
  | statement (rest : Body)
  | returnIf (rest : Body)
  | returnUnless (rest : Body)
  | ifEnd (arm : Body)
  | send (selector : String) (body : Body)
  deriving DecidableEq, Lean.FromJson, Repr

def lower : Body → Plan
  | .raiseError => .fail
  | .systemBang => .system
  | .query => .execute
  | .statement rest => .prefixEffect (lower rest)
  | .returnUnless rest | .returnIf rest => .prefixEffect (.branch .bare (lower rest))
  | .ifEnd arm => .prefixEffect (.branch .bare (lower arm))
  | .send selector body => .forward selector (lower body)

-- Cond describes the predicate before the if or unless test.
-- Only the no-return case of a nonterminal statement may continue.
structure Source (S V : Type) where
  api : World S V
  effect : S → S → Prop
  cond : S → Bool → S → Prop
  dispatch : String → S → S → Prop
  cleanup : String → S → V → S → Prop

inductive Eval (src : Source S V) : Body → S → V → S → Prop where
  | system : src.api.system s v t → Eval src .systemBang s v t
  | query : src.api.execute s v t → Eval src .query s v t
  | step : src.effect s u → Eval src rest u v t → Eval src (.statement rest) s v t
  | earlyUnless : src.cond s false t → Eval src (.returnUnless rest) s src.api.nilValue t
  | nextUnless : src.cond s true u → Eval src rest u v t → Eval src (.returnUnless rest) s v t
  | early : src.cond s true t → Eval src (.returnIf rest) s src.api.nilValue t
  | next : src.cond s false u → Eval src rest u v t → Eval src (.returnIf rest) s v t
  | fall : src.cond s false t → Eval src (.ifEnd arm) s src.api.nilValue t
  | take : src.cond s true u → Eval src arm u v t → Eval src (.ifEnd arm) s v t
  | call : src.dispatch k s u → Eval src body u v z → src.cleanup k z v t →
      Eval src (.send k body) s v t

def model (src : Source S V) (rows : S → V → Prop) : JobState.Sem S V :=
  ⟨src.api,rows,src.cleanup⟩

theorem stateful (rows : S → V → Prop) {src : Source S V} (e : Eval src b s v t) :
    JobState.Exit (model src rows) (lower b) s v t := by
  induction e with
  | system h => exact .system h
  | query h => exact .execute h
  | step _ _ ih => exact .effect ih
  | earlyUnless _ | early _ | fall _ => exact .effect (.left .bare)
  | nextUnless _ _ ih | next _ _ ih | take _ _ ih => exact .effect (.right ih)
  | call _ _ clean ih => exact .forward ih clean

theorem simulate (e : Eval src b s v t) : Normal src.api (lower b) s v t :=
  JobState.erase (stateful (fun _ => src.api.rows) e)

theorem result (a : Public src.api) (e : Eval src b s v t) :
    ∃ k ∈ infer (lower b), denotes src.api v k := sound a (simulate e)

structure Recipe where
  owner : String
  source : String
  index : Nat
  body : Body
  deriving Lean.FromJson

structure Proposal where
  owner : String
  source : String
  index : Nat
  plan : Plan
  deriving Lean.FromJson

def agrees (a : Recipe) (b : Proposal) :=
  a.owner == b.owner && a.source == b.source && a.index == b.index &&
    decide (lower a.body = b.plan)

theorem accepted (ok : agrees a b = true) (api : Public src.api) (e : Eval src a.body s v t) :
    ∃ k ∈ infer b.plan, denotes src.api v k := by
  simp only [agrees,Bool.and_eq_true,decide_eq_true_eq] at ok
  rw [← ok.2]
  exact result api e
open JobCleanup
theorem finalRows {src : Source (Heap Cell) Value}
    (ok : agrees a b = true) (api : JobState.Rules (model src containsRows))
    (cleanup : ∀ k s v t, (k = "checkpoint" ∨ k = "withShard") →
      src.cleanup k s v t → s slot = Cell.metadata ∧ Cleanup (layout slot) k s v t)
    (keys : ∀ k ∈ JobState.required b.plan, k = "checkpoint" ∨ k = "withShard")
    (e : Eval src a.body s v t) :
    ∃ k ∈ infer b.plan, JobState.allow (model src containsRows) t v k := by
  simp only [agrees,Bool.and_eq_true,decide_eq_true_eq] at ok
  have run := stateful containsRows e
  rw [ok.2] at run
  exact rowResult (fun _ _ => Iff.rfl) cleanup api run keys
#print axioms finalRows
#print axioms accepted
#print axioms result
end JobLower
open JobLower

def main (args : List String) : IO Unit := do
  let a ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List Recipe))
  let b ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args[1]!) >>= Lean.fromJson? (α := List Proposal))
  unless a.length == 3 && b.length == 3 && (a.zip b).all (fun (x,y) => agrees x y) do
    throw (IO.userError "lowering mismatch")
  IO.println a.length
  let mut checks := 0
  for (x,y) in a.zip b do
    let .prefixEffect rest := y.plan | throw (IO.userError "missing effect")
    for alt in [{y with index := y.index+1},{y with source := ""},{y with owner := ""},
                {y with plan := rest},{y with plan := .branch y.plan .bare},
                {y with plan := .forward "foreign" y.plan}] do
      if agrees x alt then throw (IO.userError "accepted stale evidence")
      checks := checks+1
  IO.println checks
