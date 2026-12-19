import AssocDeps
namespace AssocEdgeAudit
open AssocDeps

structure Token where
  caller : Nat
  callee : Option Nat
  external : String
  deriving Lean.FromJson

def covers (r : Rule) (e : Token) :=
  match e.callee with
  | some j => r.refs.contains j
  | none => r.need.contains e.external

def audit (rules : List Rule) (tokens : List Token) :=
  tokens.all fun e => rules.all fun r => e.caller != r.head || covers r e

def valid (e : Token) (live : String → Bool) (ks : List Nat) : Prop :=
  match e.callee with
  | some j => j ∈ ks
  | none => live e.external = true

theorem closedUnder (d : Derives rules live i)
    (ok : audit rules tokens = true) (matchSet : ∀ j, Derives rules live j → j ∈ ks) :
    ∀ e ∈ tokens, e.caller = i → valid e live ks := by
  cases d with
  | step r mem enabled links =>
    intro e m eq
    have check := List.all_eq_true.mp (List.all_eq_true.mp ok e m) r mem
    simp [eq,covers] at check
    unfold valid
    cases h : e.callee with
    | some j =>
      apply matchSet j
      apply links
      simpa [h] using check
    | none =>
      apply List.all_eq_true.mp enabled
      simpa [h] using check

theorem noDangling {rules : List Rule} {ranks : List Nat}
    (same : rules.length = ranks.length) (ok : audit rules tokens = true)
    (accept : replay (schedule rules ranks) live = some ks)
    (m : e ∈ tokens) (caller : e.caller ∈ ks) : valid e live ks := by
  exact closedUnder ((checkedSchedule same accept).mp caller) ok
    (fun _ => (checkedSchedule same accept).mpr) e m rfl

#print axioms noDangling
end AssocEdgeAudit

open AssocEdgeAudit AssocDeps
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let rules ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "assoc_rules.json")) >>= Lean.fromJson? (α := List Rule))
  let tokens ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "assoc_tokens.json")) >>= Lean.fromJson? (α := List Token))
  unless tokens.length == 43 && audit rules tokens do throw (IO.userError "audit")
  for e in tokens do
    let changed := rules.map fun r =>
      if r.head != e.caller then r else
      match e.callee with
      | some j => {r with refs := r.refs.filter (· != j)}
      | none => {r with need := r.need.filter (· != e.external)}
    if audit changed tokens then throw (IO.userError "missing edge")
  IO.println "43 dependency witnesses checked"
