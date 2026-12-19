import Lean.Data.Json
namespace ScopeChain
structure Op where
  name : String
  argc : Nat
  block : Bool
deriving Lean.FromJson

inductive Shape where
| rel | chain | array | optional | row | predicate
deriving DecidableEq

def step (s : Shape) (op : Op) : Option Shape :=
  match s, op.name, op.argc, op.block with
  | .rel, "where", 0, false => some .chain
  | .chain, "not", _+1, false => some .rel
  | .rel, "select", 0, true => some .array
  | .rel, "select", _+1, false => some .rel
  | .rel, "any?", 0, true => some .predicate
  | .rel, "first", 0, false => some .optional
  | .rel, "find_by!", _+1, false => some .row
  | .rel, "load", 0, false | .rel, "none", 0, false | .rel, "all", 0, false => some .rel
  | .rel, k, _+1, false =>
    if ["where","order","group","joins","left_outer_joins","preload","includes",
        "from","with_recursive"].contains k then some .rel else none
  | _, _, _, _ => none

-- A successful API call must agree with its stipulated shape. The receiver
-- model is fixed along a chain. Failed calls have no normal successor.
inductive Run : Shape → List Op → Shape → Prop
| done (s) : Run s [] s
| next {o os s t u} : step s o = some t → Run t os u → Run s (o::os) u

def check (s : Shape) : List Op → Option Shape
| [] => some s
| o::os => (step s o).bind fun t => check t os

theorem exact_run {s os t} : check s os = some t ↔ Run s os t := by
  induction os generalizing s with
  | nil =>
    constructor
    · simp [check]; intro h; subst t; exact .done _
    · intro h; cases h; rfl
  | cons o os ih =>
    simp only [check, Option.bind_eq_some_iff]
    constructor
    · rintro ⟨u,h,g⟩; exact .next h ((ih).mp g)
    · intro h; cases h with
      | next h g => exact ⟨_,h,ih.mpr g⟩

def render (model : String) : Shape → Option String
| .rel => some "::ActiveRecord::Relation"
| .array => some ("::Array[" ++ model ++ "]")
| .row => some model
| .optional => some (model ++ "?")
| .predicate => some "bool"
| .chain => none
end ScopeChain
open Lean ScopeChain
#print axioms exact_run
def main (args : List String) : IO Unit := do
  let json ← IO.ofExcept (Json.parse (← IO.FS.readFile args.head!))
  let xs ← IO.ofExcept (fromJson? (α := List (String × List Op)) json)
  IO.println (toJson (xs.map fun (m,ops) => (check .rel ops).bind (render m))).compress

namespace ScopeChain
example : check .rel [⟨"select",1,false⟩] = some .rel := by decide
example : check .rel [⟨"select",0,true⟩] = some .array := by decide
example : check .rel [⟨"select",1,true⟩] = none := by decide
example : check .rel [⟨"first",1,false⟩] = none := by decide
example : check .rel [⟨"where",0,false⟩,⟨"first",0,false⟩] = none := by decide
example : check .rel [⟨"where",0,false⟩,⟨"not",1,false⟩] = some .rel := by decide
example : check .rel [⟨"select",0,true⟩,⟨"load",0,false⟩] = none := by decide
end ScopeChain
