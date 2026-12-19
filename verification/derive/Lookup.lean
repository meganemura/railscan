import Lean.Data.Json
namespace Lookup

inductive Exit where
  | record | absent | raised | array
  deriving DecidableEq

-- First lookup, admin fallback (including plural find), then guarded setter.
def fallback (initial : Exit) (admin : Bool) (pk : Exit) : Exit :=
  if initial == .absent && admin then pk else initial

def vote (v : Exit) (user : Bool) : Exit :=
  if v == .array && user then .raised else v

theorem excludesArray {initial pk : Exit} {admin user : Bool}
    (single : initial ≠ .array) (stable : admin = true → user = true) :
    vote (fallback initial admin pk) user ≠ .array := by
  cases initial <;> cases admin <;> cases user <;> simp_all [vote, fallback]
  cases pk <;> decide

example : vote (fallback .absent true .array) false = .array := rfl

inductive Call : String → Exit → Prop where
  | adminPath (initial pk : Exit) (admin user : Bool)
      (single : initial ≠ .array) (stable : admin = true → user = true) :
      Call "admin_vote" (vote (fallback initial admin pk) user)
  | skipped : Call "guarded_first" .absent
  | noRow : Call "guarded_first" .absent
  | hit : Call "guarded_first" .record
  | found : Call "find_by" .record
  | empty : Call "find_by" .absent
  | strict : Call "find_by!" .record
  | missing : Call "find_by!" .raised
  | existing : Call "find_or_initialize_by" .record
  | fresh : Call "find_or_initialize_by" .record

structure Query where
  op : String
  model : String
  available : List String
  deriving Lean.FromJson

def infer (q : Query) : Option String :=
  if q.op == "admin_vote" then
    if ["find_by", "find", "admin_stable", "array_writer_absent"].all q.available.contains
    then some (q.model ++ "?") else none
  else if q.available.contains q.op then
    match q.op with
    | "find_by" | "guarded_first" => some (q.model ++ "?")
    | "find_by!" | "find_or_initialize_by" => some q.model
    | _ => none
  else none

theorem result {q t v} (ok : infer q = some t) (call : Call q.op v) (normal : v ≠ .raised) :
    (v = .record ∧ (t = q.model ∨ t = q.model ++ "?")) ∨
    (v = .absent ∧ t = q.model ++ "?") := by
  cases q with
  | mk op model available =>
    change Call op v at call
    cases call
    case adminPath initial pk admin user single stable =>
      have h := excludesArray (pk := pk) single stable
      simp [infer] at ok
      generalize vote (fallback initial admin pk) user = x at *
      cases x <;> simp_all
    all_goals simp [infer] at ok <;> simp_all

#print axioms result
end Lookup

open Lean Lookup
def main (args : List String) : IO Unit := do
  let [file] := args | throw (IO.userError "queries")
  let qs ← IO.ofExcept (fromJson? (α := List Query) (← IO.ofExcept (Json.parse (← IO.FS.readFile file))))
  IO.println (toJson (qs.map Lookup.infer)).compress
