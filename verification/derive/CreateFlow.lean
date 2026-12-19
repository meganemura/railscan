import Lean.Data.Json
namespace CreateFlow
inductive Op where
| create | bang | reuse | guarded
deriving Lean.FromJson, DecidableEq
structure Plan where
  op : Op
  model : String
deriving Lean.FromJson

def deps (p : Plan) := match p.op with
| .create => ["create_one"]
| .bang => ["bang_one"]
| .reuse | .guarded => ["bang_one","last_row","nonnull_guard","attrs_hash"]

def result (p : Plan) (cut : List String) : Option String :=
  if (deps p).any (cut.contains ·) then none
  else some (if p.op == .guarded then p.model ++ "?" else p.model)

-- A row may be unsaved. Its post-state class, not its persistence,
-- justifies the nominal result. Exceptions do not have a normal edge.
variable {H O : Type}
inductive Normal (build last : H → O → H → Prop) : Op → H → Option O → H → Prop
| made {op h o h'} : build h o h' → Normal build last op h (some o) h'
| previous {op h o h'} : (op = .reuse ∨ op = .guarded) → last h o h' →
    Normal build last op h (some o) h'
| skip (h) : Normal build last .guarded h none h

theorem sound {build last : H → O → H → Prop} {typed : H → O → Prop}
    {p : Plan} {cut t h v post}
    (api : ∀ a o b, build a o b → typed b o)
    (assoc : ∀ a o b, last a o b → typed b o)
    (ok : result p cut = some t) (run : Normal build last p.op h v post) :
    (t = p.model ∨ t = p.model ++ "?") ∧
    (match v with | some o => typed post o | none => t = p.model ++ "?") := by
  unfold result at ok
  split at ok
  · contradiction
  cases p with
  | mk op model =>
    simp only at run
    cases run with
    | made b => exact ⟨by grind, api _ _ _ b⟩
    | previous _ l => exact ⟨by grind, assoc _ _ _ l⟩
    | skip => simp_all
end CreateFlow
open Lean CreateFlow
#print axioms sound
def main (args : List String) : IO Unit := do
  let xs ← IO.ofExcept ((Json.parse (← IO.FS.readFile args.head!)) >>= fromJson? (α := List Plan))
  IO.println (toJson (xs.map fun p => (deps p,result p args.tail))).compress
