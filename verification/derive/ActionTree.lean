import Lean.Data.Json
namespace ActionTree
inductive Tree where
  | leaf (types : List String)
  | fork (left right : Tree)
  | attempt (body handler : Tree)
  | put (rhs : Tree)
  | memo (old rhs : Tree)
deriving Lean.FromJson, Lean.ToJson

inductive Outcome where
  | normal (ty : String)
  | raised
inductive Run : Tree → Outcome → Prop where
  | api : t ∈ ts → Run (.leaf ts) (.normal t)
  | error : Run e .raised
  | yes : Run l v → Run (.fork l r) v
  | no : Run r v → Run (.fork l r) v
  | ok : Run b (.normal t) → Run (.attempt b h) (.normal t)
  | rescue : Run b .raised → Run h v → Run (.attempt b h) v
  | write : Run e (.normal t) → Run (.put e) (.normal t)
  | hit : Run old (.normal t) → Run (.memo old rhs) (.normal t)
  | miss : Run rhs v → Run (.memo old rhs) v

def infer : Tree → List String
  | .leaf ts => ts
  | .fork l r | .attempt l r | .memo l r => infer l ++ infer r
  | .put e => infer e

theorem bound (h : Run e v) : ∀ t, v = .normal t → t ∈ infer e := by
  induction h with
  | api mem => simp [infer, mem]
  | error => simp
  | yes _ ih | ok _ ih | hit _ ih =>
    exact fun t eq => List.mem_append_left _ (ih t eq)
  | no _ ih | miss _ ih | rescue _ _ _ ih =>
    exact fun t eq => List.mem_append_right _ (ih t eq)
  | write _ ih => exact ih

theorem sound (h : Run e (.normal t)) : t ∈ (infer e).eraseDups := by
  simpa using bound h t rfl
end ActionTree
#print axioms ActionTree.sound
open Lean ActionTree
def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let .ok trees := Json.parse data >>= fromJson? (α := List Tree)
    | throw (IO.userError "invalid trees")
  IO.println (toJson (trees.map fun t => (infer t).eraseDups)).compress
