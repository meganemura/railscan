import Lean.Data.Json
namespace TopicFlow

inductive Expr where
| api (dep ty : String)
| alt (x y : Expr)
| ensureNormal (x : Expr)
| transaction (x : Expr)

-- Only normal outcomes. ensure with no non-local return can discard an
-- outcome by raising. A swallowed ActiveRecord::Rollback returns nil.
inductive Normal : Expr → String → Prop
| api (k t) : Normal (.api k t) t
| left {x y t} : Normal x t → Normal (.alt x y) t
| right {x y t} : Normal y t → Normal (.alt x y) t
| cleanup {x t} : Normal x t → Normal (.ensureNormal x) t
| commit {x t} : Normal x t → Normal (.transaction x) t
| rollback (x) : Normal (.transaction x) "nil"

def infer : Expr → List String
| .api _ t => [t]
| .alt x y => infer x ++ infer y
| .ensureNormal x => infer x
| .transaction x => infer x ++ ["nil"]

theorem bound {x t} (h : Normal x t) : t ∈ infer x := by
  induction h <;> simp_all [infer]

def deps : Expr → List String
| .api k _ => [k]
| .alt x y => deps x ++ deps y
| .ensureNormal x => "cleanup" :: deps x
| .transaction x => "transaction" :: deps x

open Expr
def optional (x : Expr) := alt x (.api "nil" "nil")
def storyFlag := alt (api "present" "bool") (api "id_compare" "bool")
def headline := optional (api "headline_tap" "::Story")
def plans : List (Nat × List String × Expr) :=
  [(935, [], storyFlag), (936, [], storyFlag),
   (774, [], alt storyFlag (api "comment_flag" "bool")),
   (787, [], optional (alt (api "788" "bool") (api "789" "bool"))),
   (1020, [], api "order" "::ActiveRecord::Relation"),
   (1022, [], api "integer_compare" "bool"),
   (1023, [], headline),
   (937, [], alt (api "self_story" "::Story") headline),
   (938, [], alt (api "none" "::ActiveRecord::Relation") (api "where" "::ActiveRecord::Relation")),
   (1029, ["::Story"], transaction (alt (api "save!" "true")
     (optional (api "moved_each" "::Array[::Story]")))),
   (1035, ["::Story","::String"], ensureNormal (optional (api "topic_reader" "::Topic")))]
end TopicFlow

#print axioms TopicFlow.bound
open TopicFlow
def main : IO Unit :=
  IO.println (Lean.toJson (plans.map fun (i, args, e) =>
    (i, (deps e).eraseDups, args, (infer e).eraseDups))).compress
