import Pages

namespace Navigation

inductive Value where
  | number (n : Int)
  | text (s : String)
  | other
  deriving DecidableEq

inductive Op where
  | push (v : Value)
  | prepend (v : Value)
  | shift
  | pop

def step (xs : List Value) : Op → List Value
  | .push v => xs ++ [v]
  | .prepend v => v :: xs
  | .shift => xs.drop 1
  | .pop => xs.dropLast

def writes (P : Value → Prop) : Op → Prop
  | .push v | .prepend v => P v
  | .shift | .pop => True

theorem invariant {P : Value → Prop} {xs : List Value} {ops : List Op}
    (start : ∀ x ∈ xs, P x) (ok : ∀ op ∈ ops, writes P op) :
    ∀ x ∈ ops.foldl step xs, P x := by
  induction ops generalizing xs with
  | nil => exact start
  | cons op tail ih =>
    have h := ok op (by simp)
    apply ih _ (fun o m => ok o (List.mem_cons_of_mem _ m))
    intro x hx
    cases op with
    | shift => exact start x (List.mem_of_mem_drop hx)
    | pop => exact start x (List.dropLast_subset _ hx)
    | push v =>
      simp [step] at hx
      rcases hx with m | rfl
      · exact start _ m
      · exact h
    | prepend v =>
      simp [step] at hx
      rcases hx with rfl | m
      · exact h
      · exact start _ m

example : Value.text "..." ∈ step [.number 1] (.push (.text "...")) := by decide

def tag : Op → String
  | .push (.number _) => "pushInt"
  | .push (.text _) => "pushText"
  | .prepend (.number _) => "prependInt"
  | .prepend (.text _) => "prependText"
  | .shift => "shift"
  | .pop => "pop"
  | _ => "unsupported"

def accepted (e : String) :=
  ["pushInt","prependInt","pushText","prependText","shift","pop"].contains e

theorem trace {xs : List Value} {ops : List Op} {edits : List String}
    (init : ∀ x ∈ xs, x ≠ .other)
    (covered : ∀ op ∈ ops, tag op ∈ edits) (ok : edits.all accepted = true) :
    ∀ x ∈ ops.foldl step xs, x ≠ .other := by
  apply invariant init
  intro op m
  have h := List.all_eq_true.mp ok _ (covered op m)
  cases op with
  | shift | pop => trivial
  | push v | prepend v => cases v <;> simp_all [tag,accepted,writes]

structure Plan where
  per : String
  cap : String
  pages : String
  count : List String
  links : List String
  edits : List String
  deriving Lean.FromJson

def int := "::Integer"
def infer (p : Plan) (prior : Keys.Arm) (a : List String) :=
  let base := a.contains "integer"
  let cap := base && prior.actual.contains (p.per,some int)
  let total := cap && a.contains "conversion"
  let links := total && ["pageReader","range","mutation"].all a.contains &&
    p.edits.all accepted
  (if base then p.count.map (·,int) else []) ++
  (if cap then [(p.cap,int)] else []) ++
  (if total then [(p.pages,int)] else []) ++
  (if links then p.links.zip [int,int,"::Array[::Integer | ::String]"] else [])

def check (p : Plan) (prior arm : Keys.Arm) : Bool :=
  let ids := [p.cap,p.pages] ++ p.count ++ p.links
  let add := infer p prior arm.available
  decide ids.Nodup && p.count.length == 3 && p.links.length == 3 &&
    ids.all (fun id => prior.actual.contains (id,none)) &&
    decide (prior.actual.map (fun (id,t) => (id,t.or (add.lookup id))) = arm.actual)

structure Bundle where
  plan : Plan
  arms : List Keys.Arm
  deriving Lean.FromJson

#print axioms invariant
#print axioms trace
end Navigation
open Lean
def Navigation.replay (args : List String) : IO (Keys.Arm × List Bool) := do
  let file::chain := args | throw (IO.userError "navigation pages graphs actions pairs keys")
  let b ← IO.ofExcept (fromJson? (α := Navigation.Bundle) (← IO.ofExcept (Json.parse (← IO.FS.readFile file))))
  let (prior,checks) ← Pages.replay chain
  unless checks == List.replicate 7 true ++ List.replicate 5 false do throw (IO.userError "prior")
  let some top := b.arms.head? | throw (IO.userError "missing baseline")
  return (top,b.arms.map (Navigation.check b.plan prior) ++
    [Navigation.check { b.plan with edits := "pushOther" :: b.plan.edits } prior top])

def main (args : List String) : IO Unit := do
  let (_,checks) ← Navigation.replay args
  IO.println (toJson checks).compress
