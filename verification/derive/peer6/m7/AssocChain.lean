import Lean
namespace AssocChain
-- Concrete values carry identities. Class tests concern a nominal upper bound.
inductive Value where
  | nil | flag (b : Bool) | obj (cls : String) (id : Nat)
  deriving DecidableEq, Repr
inductive Ty where
  | opt (cls : String) | obj (cls : String) | bool
  deriving DecidableEq, Repr

def fits : Ty → Value → Prop
  | .opt c,v => v = .nil ∨ ∃ i, v = .obj c i
  | .obj c,v => ∃ i, v = .obj c i
  | .bool,v => ∃ b, v = .flag b

inductive Expr where
  | source (id : String)
  | branch (left right : Expr)
  | tap (body : Expr)
  | cleanup (body : Expr)
  | safe (owner : String) (recv body : Expr)
  | strict (owner : String) (recv body : Expr)
  deriving Lean.FromJson

abbrev Env := String → Option Ty

def matchesOwner (c : String) : Ty → Bool
  | .opt d | .obj d => c == d
  | .bool => false

def infer (a : Env) : Expr → Option Ty
  | .source k => a k
  | .branch l r => do
    let x ← infer a l
    let y ← infer a r
    if x == y then some x else
    match x,y with
    | .obj c,.opt d | .opt c,.obj d => if c == d then some (.opt c) else none
    | _,_ => none
  | .tap b | .cleanup b => infer a b
  | .safe c recv b => do
    let target ← infer a recv
    if !(matchesOwner c target) then none else
      match ← infer a b with
      | .obj c | .opt c => some (.opt c)
      | _ => none
  | .strict c recv b => do
    let target ← infer a recv
    if !(matchesOwner c target) then none else
      infer a b

-- The receiver and callee are evaluated in distinct states. The caller
-- must supply dispatch coverage at every source occurrence. Cleanup and
-- tap return normally without replacing the original result.
inductive Eval (src : String → Value → Prop) : Expr → Value → Prop
  | read : src k v → Eval src (.source k) v
  | left : Eval src l v → Eval src (.branch l r) v
  | right : Eval src r v → Eval src (.branch l r) v
  | tap : Eval src b v → Eval src (.tap b) v
  | cleanup : Eval src b v → Eval src (.cleanup b) v
  | skip : Eval src r .nil → Eval src (.safe c r b) .nil
  | send : Eval src r (.obj c i) → Eval src b v → Eval src (.safe c r b) v
  | strict : Eval src r (.obj c i) → Eval src b v → Eval src (.strict c r b) v

theorem sound (h : ∀ k v t, a k = some t → src k v → fits t v)
    (r : Eval src e v) : ∀ t, infer a e = some t → fits t v := by
  induction r with
  | read p => exact fun _ ok => h _ _ _ ok p
  | tap _ ih | cleanup _ ih => exact ih
  | strict _ _ _ ih =>
    intro t ok
    simp [infer,Option.bind_eq_some_iff] at ok
    grind
  | skip =>
    intro t ok
    simp [infer,Option.bind_eq_some_iff] at ok
    grind [fits]
  | send _ _ _ ih =>
    intro t ok
    simp [infer,Option.bind_eq_some_iff] at ok
    grind [fits]
  | left _ ih | right _ ih =>
    intro t ok
    simp [infer,Option.bind_eq_some_iff] at ok
    grind [fits]

#print axioms sound
end AssocChain

namespace AssocChain
open Expr

def templates : List (Nat × Expr) :=
  let storyTopic := source "Story#topic"
  let topicHeadline := tap (source "Topic#super.headline")
  let headline := branch (source "selfStory") (strict "Topic" storyTopic topicHeadline)
  let comparison := branch (source "present") (strict "Topic" storyTopic (source "idComparison"))
  [(935,comparison),(936,comparison),(937,headline),
   (998,safe "Category" (source "Tag#category") (source "Category#category")),
   (1000,source "Category.find_by"),(1023,topicHeadline),
   (1032,strict "Story" topicHeadline (source "interpolate")),
   (1035,cleanup storyTopic)]

def baseline : Env
  | "Story#topic" => some (.opt "Topic")
  | "Topic#super.headline" => some (.opt "Story")
  | "selfStory" => some (.obj "Story")
  | "present" | "idComparison" => some .bool
  | "Tag#category" | "Category.find_by" => some (.opt "Category")
  | "Category#category" => some (.opt "String")
  | "interpolate" => some (.obj "String")
  | _ => none

def render : Ty → String
  | .opt n => "::" ++ n ++ "?"
  | .obj n => "::" ++ n
  | .bool => "bool"

def output (a : Env) := templates.filterMap fun (i,e) =>
  (infer a e).map fun t => (i,render t)

theorem projected (env : ∀ k v t, a k = some t → src k v → fits t v)
    (ok : (i,text) ∈ output a) :
    ∃ e t, (i,e) ∈ templates ∧ render t = text ∧ ∀ v, Eval src e v → fits t v := by
  obtain ⟨⟨idx,e⟩,mem,other⟩ := List.mem_filterMap.mp ok
  obtain ⟨t,bound,pair⟩ := Option.map_eq_some_iff.mp other
  simp only [Prod.mk.injEq] at pair
  exact ⟨e,t,pair.1 ▸ mem,pair.2,fun _ r => sound env r _ bound⟩

#print axioms projected
end AssocChain
open AssocChain
def main (args : List String) : IO Unit := do
  let cuts := ["","Story#topic","Topic#super.headline","selfStory","present",
    "idComparison","Tag#category","Category#category","Category.find_by","interpolate"]
  let results := cuts.map fun lost =>
    (lost,output fun key => if key == lost then none else baseline key)
  IO.FS.writeFile (args.head! ++ "/assoc_chain.json") (Lean.toJson results).compress
