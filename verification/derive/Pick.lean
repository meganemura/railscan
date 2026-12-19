import Outcomes

namespace Pick

inductive Result where
  | integer | missing
  deriving DecidableEq

-- Single bigint projection may be NULL or there may be no row.
def receiver : Result → String
  | .integer => "Integer.to_i"
  | .missing => "NilClass.to_i"

structure Chain where
  base : Outcomes.Batch
  argument : String
  result : String
  column : String
  keyType : String
  args : List String
  dependencies : List String
  callers : List String
  actual : List (String × Option String)
  deriving Lean.FromJson

def projects (c : Chain) : Bool :=
  c.column == "bigint" && c.keyType == "string" &&
    !c.args.isEmpty && c.args.all (· == "string") &&
    ["schema","where","pick","dispatch"].all c.dependencies.contains

def supports (c : Chain) : Bool :=
  projects c && [receiver .integer,receiver .missing].all c.dependencies.contains

def update (c : Chain) (p : String × Option String) :=
  if p.1 == c.argument && projects c then (p.1,some "::String")
  else if p.1 == c.result && projects c then (p.1,some "::Integer?")
  else if c.callers.contains p.1 && supports c then (p.1,some "::Integer")
  else p

def check (c : Chain) : Bool :=
  Outcomes.check c.base &&
  decide (c.argument :: c.result :: c.callers).Nodup &&
  (c.argument :: c.result :: c.callers).all (fun id => c.base.actual.contains (id,none)) &&
  decide (c.base.actual.map (update c) = c.actual)

theorem both (c : Chain) (ok : supports c = true) (v : Result) :
    projects c = true ∧ receiver v ∈ c.dependencies := by
  cases v <;> simp [supports] at ok <;> simp [ok]

theorem retained {c : Chain} (ok : check c = true) :
    c.actual.map Prod.fst = c.base.actual.map Prod.fst := by
  simp only [check, Bool.and_eq_true, decide_eq_true_eq] at ok
  rw [← ok.2,List.map_map]
  congr 1
  funext p
  simp only [Function.comp_apply,update]
  split
  · rfl
  split
  · rfl
  split <;> rfl

theorem callerEvidence {c : Chain} {key : String}
    (member : key ∈ c.callers) (arg : key ≠ c.argument) (ret : key ≠ c.result)
    (derived : update c (key,none) = (key,some "::Integer")) (v : Result) :
    projects c = true ∧ receiver v ∈ c.dependencies := by
  simp [update,member,arg,ret] at derived
  exact both c derived v

#print axioms callerEvidence
#print axioms both
#print axioms retained
end Pick
open Lean
def main (args : List String) : IO Unit := do
  let [file] := args | throw (IO.userError "chains")
  let qs ← IO.ofExcept (fromJson? (α := List Pick.Chain) (← IO.ofExcept (Json.parse (← IO.FS.readFile file))))
  IO.println (toJson (qs.map Pick.check)).compress
