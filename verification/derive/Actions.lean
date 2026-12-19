import Pairs
namespace Actions

-- Only callers continuing past the early return execute the send.
def error (v : Lookup.Exit) (merged : Bool) : Bool := v == .absent || merged

theorem continuing {q : Lookup.Query} {t v merged}
    (typed : Lookup.infer q = some t) (call : Lookup.Call q.op v)
    (normal : v ≠ .raised) (past : error v merged = false) :
    v = .record := by
  rcases Lookup.result typed call normal with h | h
  · exact h.1
  · simp [error,h.1] at past

theorem extraGuard (v : Lookup.Exit) (merged : Bool) :
    (error v merged || v == .absent) = error v merged := by
  cases v <;> cases merged <;> decide

example : (false || Lookup.Exit.absent == .absent) ≠ false := by decide

inductive Result where
  | saved | missing | raised
  deriving DecidableEq

inductive Run : Bool → Result → Prop where
  | commit (conditional : Bool) : Run conditional .saved
  | skip : Run true .missing
  | failed (conditional : Bool) : Run conditional .raised

def output (conditional : Bool) := if conditional then "true?" else "true"

theorem saveResult {conditional r} (run : Run conditional r) (normal : r ≠ .raised) :
    r = .saved ∨ (r = .missing ∧ output conditional = "true?") := by
  cases run <;> simp_all [output]

structure Plan where
  first : String
  second : String
  ret : String
  kind : String
  target : String
  deriving Lean.FromJson

def supported (a : List String) (ps : List Plan) (p : Plan) :=
  ["schema","dispatch","save!"].all a.contains &&
  match p.kind with
  | "direct" => a.contains "first_or_initialize"
  | "optional" => a.contains "find_by"
  | "forward" => a.contains "find_by" && a.contains "associations" &&
      ps.any (fun q => q.ret == p.target && q.kind == "optional")
  | _ => false

def slots (p : Plan) := [p.first,p.second,p.ret]

def derive (a : List String) (ps : List Plan) (p : Plan) :=
  if supported a ps p then
    let objects := p.kind == "forward"
    [(p.first,if objects then "::Story" else "::Integer"),
     (p.second,if objects then "::User" else "::Integer"),
     (p.ret,output (p.kind != "direct"))]
  else []

def check (prior : Keys.Arm) (ps : List Plan) (arm : Keys.Arm) : Bool :=
  let ids := ps.flatMap slots
  let add := ps.flatMap (derive arm.available ps)
  decide ids.Nodup && ids.all (fun id => prior.actual.contains (id,none)) &&
    decide (prior.actual.map (fun (id,t) => (id,t.or (add.lookup id))) = arm.actual)

theorem forwards {a ps p} (kind : p.kind = "forward") (ok : supported a ps p = true) :
    ∃ q ∈ ps, q.ret = p.target ∧ q.kind = "optional" ∧ supported a ps q = true := by
  simp [supported,kind] at ok
  obtain ⟨common,⟨find,_⟩,q,m,h,k⟩ := ok
  exact ⟨q,m,h,k,by simp [supported,k,common.1,common.2.1,common.2.2,find]⟩

structure Edge where
  finder : String
  first : String
  second : String
  ids : Bool
  deriving Lean.FromJson

def covered (arm : Keys.Arm) (ps : List Plan) (facts : List String) (e : Edge) : Bool :=
  ["stableLocal","absentStops","dispatch","userPresent"].all facts.contains &&
  arm.actual.contains (e.finder,some "::Story?") &&
  ps.any (fun p => p.first == e.first && p.second == e.second &&
    p.kind == (if e.ids then "direct" else "forward")) &&
  (if e.ids then
    facts.contains "idsPresent" &&
    arm.actual.contains (e.first,some "::Integer") &&
    arm.actual.contains (e.second,some "::Integer")
  else
    arm.actual.contains (e.first,some "::Story") &&
    arm.actual.contains (e.second,some "::User"))

theorem needsUser {arm ps facts e} (ok : covered arm ps facts e = true) :
    "userPresent" ∈ facts := by
  simp only [covered,Bool.and_eq_true,List.all_cons] at ok
  simpa using ok.1.1.1.2.2.2.1

structure Probe where
  facts : List String
  expected : List Bool
  deriving Lean.FromJson

structure Bundle where
  edges : List Edge
  probes : List Probe
  plans : List Plan
  arms : List Keys.Arm
  withdrawn : Keys.Arm
  deriving Lean.FromJson
#print axioms needsUser
#print axioms continuing
#print axioms extraGuard
#print axioms saveResult
#print axioms forwards
end Actions
open Lean
def main (args : List String) : IO Unit := do
  let [file,pairs,keys] := args | throw (IO.userError "actions pairs keys")
  let b ← IO.ofExcept (fromJson? (α := Actions.Bundle) (← IO.ofExcept (Json.parse (← IO.FS.readFile file))))
  let p ← IO.ofExcept (fromJson? (α := Pairs.Batch) (← IO.ofExcept (Json.parse (← IO.FS.readFile pairs))))
  let k ← IO.ofExcept (fromJson? (α := Keys.Bundle) (← IO.ofExcept (Json.parse (← IO.FS.readFile keys))))
  let some prior := p.arms.head? | throw (IO.userError "missing baseline")
  unless prior.available == ["schema","pluck","to_h","dispatch"] &&
    p.prior.available == ["dispatch","schema","stringEquality","find_by","find_by!"] &&
    Pairs.noSchema k p do throw (IO.userError "bad dependency environment")
  unless Pick.check k.prior && Keys.check k.prior k.keys p.prior && Pairs.check p prior do
    throw (IO.userError "invalid prior")
  let some baseline := b.arms.head? | throw (IO.userError "missing actions")
  unless Actions.check prior b.plans baseline do throw (IO.userError "invalid baseline")
  for probe in b.probes do
    unless b.edges.map (Actions.covered baseline b.plans probe.facts) == probe.expected do
      throw (IO.userError "call mismatch")
  let rollback := fun (arm : Keys.Arm) =>
    !arm.available.contains "schema" && Actions.check p.withdrawn b.plans arm &&
      decide (arm.actual = k.prior.base.actual)
  IO.println (toJson (b.arms.map (Actions.check prior b.plans) ++
    [rollback b.withdrawn,rollback { b.withdrawn with actual := prior.actual }])).compress
