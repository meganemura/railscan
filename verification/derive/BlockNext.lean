import Lean.Data.Json
namespace BlockNext

inductive Expr where
| leaf (law : String) (ty : String)
| choice (a b : Expr)
| seq (a b : Expr)
| jump (v : Expr)
| transaction (body : Expr)
| writer (rhs : Expr)

-- A true flag represents Ruby next targeted at the nearest block.
inductive Eval : Expr → Bool → String → Prop
| api (k v) : Eval (.leaf k v) false v
| left {a b j v} : Eval a j v → Eval (.choice a b) j v
| right {a b j v} : Eval b j v → Eval (.choice a b) j v
| skip {a b v} : Eval a true v → Eval (.seq a b) true v
| cont {a b j u v} : Eval a false u → Eval b j v → Eval (.seq a b) j v
| jump {a j v} : Eval a j v → Eval (.jump a) true v
| commit {a j v} : Eval a j v → Eval (.transaction a) false v
| rollback {a} : Eval (.transaction a) false "nil"
-- On normal writer completion Ruby assignment returns the RHS, even if
-- the setter method returned a different value.
| assign {a v} (setterResult : String) : Eval a false v → Eval (.writer a) false v
| bypass {a v} : Eval a true v → Eval (.writer a) true v

def infer : Expr → Bool → List String
| .leaf _ v, j => if j then [] else [v]
| .choice a b, j => infer a j ++ infer b j
| .seq a b, j => (if j then infer a true else []) ++
    (if (infer a false).isEmpty then [] else infer b j)
| .jump a, j => if j then infer a false ++ infer a true else []
| .transaction a, j => if j then [] else infer a false ++ infer a true ++ ["nil"]
| .writer a, j => infer a j

theorem sound {e j v} (h : Eval e j v) : v ∈ infer e j := by
  induction h with
  | cont _ _ prev ih =>
    have live := List.ne_nil_of_mem prev
    simp [infer,live,ih]
  | @jump a k v _ ih | @commit a k v _ ih => cases k <;> simp [infer,ih]
  | _ => simp_all [infer]

def deps : Expr → List String
| .leaf k _ => [k]
| .choice a b | .seq a b => deps a ++ deps b
| .jump a => "next" :: deps a
| .transaction a => "transaction" :: deps a
| .writer a => "assignment" :: deps a

open Expr
def nullable (x : Expr) := choice x (leaf "guard" "nil")
def cache := nullable (leaf "rm_f" "::Array[::String]")
def saved := choice (leaf "save!" "true") (leaf "save!" "nil")
def unmerge := transaction (seq (choice (jump saved) (leaf "guard" "nil")) cache)
def token := writer (leaf "random_str" "::String")
def plans : List (Nat × Expr) :=
  [(548,nullable (choice (leaf "rename" "::Integer") (leaf "logger" "true"))),
   (550,cache),(871,nullable cache),(1019,cache),(1031,unmerge),
   (1061,nullable token),(1062,nullable token),(1063,nullable token),(1088,token),
   (1119,transaction (leaf "create!" "::Username")),
   (1120,leaf "regexp" "::String"),(1121,leaf "regexp" "::String")]

example : Eval unmerge false "true" :=
  .commit (.skip (.left (.jump (.left (.api _ _)))))
example : "true" ∉ infer cache false := by decide
example : Eval token false "::String" := .assign "false" (.api _ _)
example : Eval (.transaction (.leaf "create!" "::Username")) false "nil" := .rollback
end BlockNext
#print axioms BlockNext.sound
open BlockNext
def main : IO Unit :=
  IO.println (Lean.toJson (plans.map fun (i,x) =>
    (i,(deps x).eraseDups,(infer x false).eraseDups))).compress
