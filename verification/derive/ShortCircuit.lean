import Lean.Data.Json
namespace ShortCircuit

inductive Value where
| yes | no | null | other
deriving DecidableEq, Lean.ToJson
def truth : Value → Bool
| .yes | .other => true
| _ => false

inductive Expr where
| leaf (contract : String)
| both (x y : Expr)
| either (x y : Expr)
deriving Lean.FromJson

def domain (cut : List String) (k : String) : List Value :=
  if !(["!", "==", "!=", ">", "<", ">=", "active?", "all?", "any?", "empty?", "present?", "before?", "after?", "new_record?", "is_deleted?", "is_moderated?", "is_banned?", "can_submit_stories?", "is_moderator?", "safe/is_moderator?"].contains k) || cut.contains k then [.yes,.no,.null,.other]
  else if k.startsWith "safe/" then [.yes,.no,.null] else [.yes,.no]

-- Contract recognition and dispatch remain external premises.
inductive Normal (cut : List String) : Expr → Value → Prop
| atom {v k} : v ∈ domain cut k → Normal cut (.leaf k) v
| stopAnd {v x y} : Normal cut x v → truth v = false → Normal cut (.both x y) v
| goAnd {u x y v} : Normal cut x u → truth u = true → Normal cut y v → Normal cut (.both x y) v
| stopOr {v x y} : Normal cut x v → truth v = true → Normal cut (.either x y) v
| goOr {u x y v} : Normal cut x u → truth u = false → Normal cut y v → Normal cut (.either x y) v

def infer (cut : List String) : Expr → List Value
| .leaf k => domain cut k
| .both x y => ((infer cut x).filter fun v => !truth v) ++ infer cut y
| .either x y => (infer cut x).filter truth ++ infer cut y

theorem covers {cut e v} (h : Normal cut e v) : v ∈ infer cut e := by
  induction h <;> simp_all [infer]

def render (vs : List Value) : Option String :=
  if vs.contains .other then none else if vs.contains .null then some "bool?" else some "bool"

theorem accepted {cut e v t} (h : Normal cut e v) (ok : render (infer cut e) = some t) :
    v = .yes ∨ v = .no ∨ (v = .null ∧ t = "bool?") := by
  have m := covers h
  cases v <;> simp_all [render] <;> split at ok <;> simp_all

end ShortCircuit
open Lean ShortCircuit
#print axioms accepted
def main (args : List String) : IO Unit := do
  let json ← IO.ofExcept (Json.parse (← IO.FS.readFile args.head!))
  let es ← IO.ofExcept (fromJson? (α := List Expr) json)
  IO.println (toJson (es.map fun e => render (infer args.tail e))).compress
