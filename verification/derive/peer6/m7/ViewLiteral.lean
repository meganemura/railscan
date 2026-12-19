import HostPoolCore
open HostPool
namespace ViewLiteral

inductive Expr where
  | text | number | yes | no | absent
  | branch (left right : Expr)
  deriving Lean.FromJson

inductive Value where
  | text (s : String)
  | number (n : Int)
  | flag (b : Bool)
  | absent

def tag : Value → String
  | .text _ => "::String"
  | .number _ => "::Integer"
  | .flag _ => "bool"
  | .absent => "nil"

def infer : Expr → List String
  | .text => ["::String"]
  | .number => ["::Integer"]
  | .yes | .no => ["bool"]
  | .absent => ["nil"]
  | .branch l r => infer l ++ infer r

inductive Returns : Expr → Value → Prop where
  | text : Returns .text (.text s)
  | number : Returns .number (.number n)
  | yes : Returns .yes (.flag true)
  | no : Returns .no (.flag false)
  | absent : Returns .absent .absent
  | left : Returns l v → Returns (.branch l r) v
  | right : Returns r v → Returns (.branch l r) v

theorem sound (run : Returns body v) : tag v ∈ infer body := by
  induction run <;> simp_all [infer,tag]

structure Plan where
  query : Request
  body : Expr
  deriving Lean.FromJson

def emit (pool : Array Record) (p : Plan) :=
  if check pool p.query then infer p.body else []

theorem reread {p : Plan} (read : decoded = emit pool p) (issued : decoded ≠ [])
    (scope : k ∈ p.query.hosts)
    (align : ∀ i ∈ p.query.refs, ∀ e, pool[i]? = some e →
      e.methodId = p.query.methodId → e.row.host = k → e.row.publicLookup = true →
      e.row.effective = some 1 → Returns p.body v) :
    tag v ∈ decoded := by
  rw [read] at issued ⊢
  unfold emit at issued ⊢
  split at issued
  next ok =>
    rw [ite_eq_left ok]
    obtain ⟨i,hi,e,he,hm,hk,hp,hv⟩ := exactHost ok scope
    exact sound (align i hi e he hm hk hp hv)
  next => contradiction

#print axioms reread
end ViewLiteral

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let (pool,plans) ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson?
    (α := Array Record × List ViewLiteral.Plan))
  let emitted := plans.map (ViewLiteral.emit pool)
  match (args[1]? : Option String) with
  | none => IO.println (Lean.toJson emitted).compress
  | some file =>
    let input ← IO.FS.readFile file
    let reads ← IO.ofExcept (Lean.Json.parse input >>= Lean.fromJson? (α := List (List (List String))))
    IO.println (Lean.toJson (reads.map (· == emitted))).compress
