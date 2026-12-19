import Lean.Data.Json
namespace TextExit
inductive Expr where
| leaf (contract ty : String)
| choice (a b : Expr)
| via (dep : String) (x : Expr)

inductive Normal : Expr → String → Prop
| api (k t) : Normal (.leaf k t) t
| left {a b t} : Normal a t → Normal (.choice a b) t
| right {a b t} : Normal b t → Normal (.choice a b) t
| via {x t} (d) : Normal x t → Normal (.via d x) t

def bounds : Expr → List String
| .leaf _ t => [t]
| .choice a b => bounds a ++ bounds b
| .via _ x => bounds x

def deps : Expr → List String
| .leaf k _ => [k]
| .choice a b => deps a ++ deps b
| .via d x => d :: deps x

theorem sound {x t} (h : Normal x t) : t ∈ (bounds x).eraseDups := by
  suffices t ∈ bounds x by simpa using this
  induction h <;> simp_all [bounds]

open Expr
def safe := leaf "html_safe" "::ActiveSupport::SafeBuffer"
def text := leaf "literal" "::String"
def join := leaf "join" "::String"
def plans : List (Nat × Expr) :=
  let html := via "to_html" (choice safe (choice safe safe))
  let reader := via "super" (choice safe (leaf "safe_navigation" "nil"))
  [509,670,719,732,738,909,1090].map (fun i => (i,html)) ++
  [510,739,910].map (fun i => (i,reader)) ++
  [(1091,via "to_raw" (choice text (leaf "to_commonmark" "::String"))),
   (527,via "concat" join),(951,via "gsub" join),(274,join),(392,join),(840,join),
   (390,choice (leaf "split" "::Array[::String]") (leaf "empty" "::Array[::String]"))]
def helpers : List (Nat × Expr) :=
  let html := fun k => leaf k "::ActiveSupport::SafeBuffer"
  let boolean := leaf "bool_ops" "bool"
  let blank := leaf "nil_branch" "nil"
  [(286,html "image_tag"), (288,choice text (choice text text)), (289,html "content_tag"),
   (298,choice (html "link_to") blank), (331,choice (leaf "score_reader" "::Integer") text),
   (333,choice (leaf "number_to_human" "::String") text),
   (335,choice text (leaf "url_input" "::String")),
   (341,html "content_tag"),(344,html "content_tag"),
   (350,choice boolean boolean), (361,choice boolean (choice (leaf "try_bool" "bool") blank))]
end TextExit
open Lean TextExit
#print axioms sound
def main (args : List String) : IO Unit :=
  IO.println (toJson ((if args == ["helpers"] then helpers else plans).map fun (i,e) => (i,(deps e).eraseDups,(bounds e).eraseDups))).compress
