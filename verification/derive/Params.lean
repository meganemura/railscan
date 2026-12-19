import Lean.Data.Json
namespace Params
-- Conditional normal-result model, not a proof of Rails internals.
inductive Value where
  | params | other
  deriving DecidableEq

inductive Normal (prior : Value) : List String → Value → Prop where
  | direct : Normal prior ["permit"] .params
  | required : Normal prior ["require","permit"] .params
  | expectHash : Normal prior ["expectHash"] .params
  | merge {ops} : Normal prior ops .params → Normal prior ("merge" :: ops) .params
  | bindLocal {ops v} : Normal prior ops v → Normal prior ("local" :: ops) v
  | miss {ops v} : Normal prior ops v → Normal prior ("memo" :: ops) v
  | hit {ops} : Normal prior ("memo" :: ops) prior

def check (memoOK : Bool) : List String → Bool
  | [] => false
  | op :: rest =>
    if op == "memo" then memoOK && check memoOK rest
    else if op == "merge" || op == "local" then check memoOK rest
    else if op == "require" then rest == ["permit"]
    else (op == "permit" || op == "expectHash") && rest.isEmpty

theorem normalBound {memoOK prior ops v} (ok : check memoOK ops = true)
    (stable : memoOK = true → prior = .params) (run : Normal prior ops v) : v = .params := by
  induction run with
  | direct | required | expectHash | merge => rfl
  | bindLocal _ ih => exact ih (by simpa [check] using ok)
  | miss _ ih =>
    simp [check] at ok
    exact ih ok.2
  | hit =>
    simp [check] at ok
    exact stable ok.1

theorem memoCounterexample : Normal .other ["memo","permit"] .other ∧
    check false ["memo","permit"] = false := ⟨.hit,rfl⟩

structure Query where
  ops : List String
  memoOK : Bool
  available : List String
  deriving Lean.FromJson

def derive (q : Query) : Option String :=
  if check q.memoOK q.ops && q.ops.all (q.available.contains ·) then
    some "::ActionController::Parameters"
  else none

theorem revoke {q : Query} {op} (needed : op ∈ q.ops) (missing : op ∉ q.available) :
    derive q = none := by
  unfold derive
  split
  · rename_i h
    exact False.elim (missing (List.contains_iff_mem.mp
      (List.all_eq_true.mp (Bool.and_eq_true_iff.mp h).2 op needed)))
  · rfl
-- A prior read either misses or sees a value established on an earlier
-- normal call. This is an explicit closed-writer premise.
inductive Cell where
  | empty
  | stored (value : Value)

inductive Reachable : Cell → Prop where
  | fresh : Reachable .empty
  | reset : Reachable .empty
  | fill : Reachable .empty → Reachable (.stored .params)
  | preserve {v} : Reachable v → Reachable v

theorem cached {v} (h : Reachable (.stored v)) : v = .params := by
  have inv : ∀ c, Reachable c → c = .empty ∨ c = .stored .params := by
    intro c path
    induction path with
    | fresh | reset => exact Or.inl rfl
    | fill => exact Or.inr rfl
    | preserve _ ih => exact ih
  simpa using inv _ h

theorem permitted {q t prior v} (h : derive q = some t)
    (hit : q.memoOK = true → Reachable (.stored prior))
    (run : Normal prior q.ops v) : t = "::ActionController::Parameters" ∧ v = .params := by
  unfold derive at h
  split at h
  · rename_i ok
    exact ⟨(Option.some.inj h).symm,normalBound (Bool.and_eq_true_iff.mp ok).1
      (fun e => cached (hit e)) run⟩
  · contradiction
#print axioms cached
#print axioms permitted
#print axioms normalBound
#print axioms memoCounterexample
#print axioms revoke
end Params

open Lean Params
def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "queries")
  let qs ← IO.ofExcept (fromJson? (α := List Query) (← IO.ofExcept (Json.parse (← IO.FS.readFile path))))
  IO.println (toJson (qs.map derive)).compress
