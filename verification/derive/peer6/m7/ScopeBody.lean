import Lean.Data.Json
namespace ScopeBody

inductive Value where
  | relation | chain | absent | no | scalar
  deriving Lean.FromJson, DecidableEq

inductive Expr where
  | base | gap | truthy | falsy
  | whereArgs (r : Expr)
  | whereChain (r : Expr)
  | negate (r : Expr)
  | unionOf (l r : Expr)
  | branch (l r : Expr)
  deriving Lean.FromJson

inductive Run : Expr → Value → Prop where
  | start : Run .base .relation
  | unknown : Run .gap v
  | truthy : Run .truthy .scalar
  | nil : Run .falsy .absent
  | no : Run .falsy .no
  | query : Run r .relation → Run (.whereArgs r) .relation
  | chain : Run r .relation → Run (.whereChain r) .chain
  | neg : Run r .chain → Run (.negate r) .relation
  | unionOf : Run l .relation → Run r .relation → Run (.unionOf l r) .relation
  | left : Run l v → Run (.branch l r) v
  | right : Run r v → Run (.branch l r) v

def infer : Expr → List Value
  | .base => [.relation]
  | .gap => [.relation,.chain,.absent,.no,.scalar]
  | .truthy => [.scalar]
  | .falsy => [.absent,.no]
  | .whereArgs r => if infer r == [.relation] then [.relation] else [.relation,.scalar]
  | .whereChain r => if infer r == [.relation] then [.chain] else [.chain,.scalar]
  | .negate r => if infer r == [.chain] then [.relation] else [.relation,.scalar]
  | .unionOf l r => if infer l == [.relation] && infer r == [.relation] then [.relation] else [.relation,.scalar]
  | .branch l r => infer l ++ infer r

def wrap (x : Value) :=
  match x with
  | .absent | .no => Value.relation
  | v => v

def valid (e : Expr) := (infer e).all (fun v => wrap v == .relation)

theorem sound (run : Run e v) : v ∈ infer e := by
  induction run with
  | @unknown x => cases x <;> simp [infer]
  | query | neg | unionOf | chain => simp only [infer]; split <;> simp
  | left _ ih => exact List.mem_append_left _ ih
  | right _ ih => exact List.mem_append_right _ ih
  | _ => simp [infer]

theorem normal (ok : valid e = true) (run : Run e v) : wrap v = .relation :=
  beq_iff_eq.mp (List.all_eq_true.mp ok v (sound run))

#print axioms normal
end ScopeBody

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let xs ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List ScopeBody.Expr))
  IO.println (Lean.toJson (xs.map ScopeBody.valid)).compress
