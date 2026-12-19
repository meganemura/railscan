import Navigation
namespace Predicates
structure Plan where
  arg : String
  ret : String
  parameter : String
  receiver : String
  foreign : String
  owner : String
  deriving Lean.FromJson

def eligible (p : Plan) (a : List String) :=
  p.parameter == p.receiver && p.foreign == p.parameter ++ "_id" &&
    p.owner == "story_id" && ["association","schema","exists?","dispatch"].all a.contains

def additions (ps : List Plan) (a : List String) :=
  ps.flatMap fun p => if eligible p a then [(p.arg,"::User"),(p.ret,"bool")] else []

-- A truthy check before another send cannot establish the type at the call.
inductive UserState where
  | absent | user | other
  deriving DecidableEq

def covered (before after : UserState) (stable : Bool) :=
  before == .user && stable && before == after

theorem argument {before after stable} (h : covered before after stable = true) :
    after = .user := by
  simp [covered] at h
  exact h.2.symm.trans h.1.1

example : covered .user .absent false = false := rfl

def check (prior : Keys.Arm) (ps : List Plan) (arm : Keys.Arm) :=
  let ids := ps.flatMap (fun p => [p.arg,p.ret])
  let add := additions ps arm.available
  decide ids.Nodup && ids.all (fun id => prior.actual.contains (id,none)) &&
    decide (prior.actual.map (fun (id,t) => (id,t.or (add.lookup id))) = arm.actual)

theorem dependencies {p a} (ok : eligible p a = true) :
    p.parameter = p.receiver ∧ "association" ∈ a ∧ "exists?" ∈ a := by
  simp [eligible] at ok
  exact ⟨ok.1.1.1,ok.2.1,ok.2.2.2.1⟩

def applyEffect (s : UserState) (op : String) :=
  if op == "keep" then s else if op == "clear" then UserState.absent else UserState.other

def reaches (ops : List String) :=
  (ops.foldl applyEffect .user) == .user

theorem stablePath (ops : List String) (ok : reaches ops = true) :
    ∀ op ∈ ops, op = "keep" := by
  have aux : ∀ (xs : List String) (s : UserState),
      xs.foldl applyEffect s = .user → s = .user ∧ ∀ op ∈ xs, op = "keep" := by
    intro xs
    induction xs with
    | nil => simp
    | cons x xs ih =>
      intro s h
      obtain ⟨first,rest⟩ := ih _ h
      unfold applyEffect at first
      split at first
      · simp_all; exact rest
      · split at first <;> contradiction
  exact (aux ops .user (by simpa [reaches] using ok)).2

structure Probe where
  effects : List String
  expected : List Bool
  deriving Lean.FromJson

def probe (p : Probe) :=
  p.effects.length == 4 && p.expected ==
    [reaches (p.effects.take 3), reaches p.effects]

structure Bundle where
  probes : List Probe
  plans : List Plan
  arms : List Keys.Arm
  deriving Lean.FromJson
#print axioms stablePath
#print axioms argument
#print axioms dependencies
end Predicates
open Lean
def main (args : List String) : IO Unit := do
  let file::chain := args | throw (IO.userError "predicates nav ...")
  let b ← IO.ofExcept (fromJson? (α := Predicates.Bundle) (← IO.ofExcept (Json.parse (← IO.FS.readFile file))))
  let (prior,checks) ← Navigation.replay chain
  unless checks == List.replicate 6 true ++ List.replicate 3 false do throw (IO.userError "prior")
  unless b.probes.length == 5 && b.probes.all Predicates.probe do throw (IO.userError "effects")
  let some top := b.arms.head? | throw (IO.userError "missing baseline")
  let wrong := b.plans.map (fun p => {p with receiver := "other"})
  IO.println (toJson (b.arms.map (Predicates.check prior b.plans) ++
    [Predicates.check prior wrong top])).compress
