import Lean.Data.Json
import Renderer
open Lean
namespace RendererBuild
structure Profile where
  keys : List String
  actual : List String
  decoded : List String
  deriving FromJson

def valid (p : Profile) :=
  !p.keys.isEmpty && decide p.keys.Nodup && !p.keys.contains "link_attributes" &&
  p.actual.length == p.keys.length && p.actual == p.decoded &&
  p.actual.all (· == "bool")

structure Row where
  options : Profile
  extensions : Profile
  owner : String
  ancestors : List String
  inner : String
  accepts : String
  outer : String
  published : List String
  deriving FromJson

def check (r : Row) :=
  valid r.options && valid r.extensions &&
  r.owner == r.inner && r.ancestors.contains r.accepts &&
  r.accepts == "::Redcarpet::Render::Base" &&
  r.outer == "::Redcarpet::Markdown" && r.published.contains r.outer

-- Entries describe symbol keys and their value tags in iteration order.
def Safe (xs : List (String × String)) :=
  ∀ x ∈ xs, x.1 ≠ "link_attributes" ∧ x.2 = "bool"

def entries (p : Profile) := p.keys.zip p.decoded

theorem safe (ok : valid p = true) : Safe (entries p) := by
  simp only [valid,Bool.and_eq_true,Bool.not_eq_true',
    beq_iff_eq,List.all_eq_true] at ok
  intro x h
  obtain ⟨⟨⟨⟨⟨_,_⟩,absent⟩,_⟩,eq⟩,all⟩ := ok
  obtain ⟨hk,ht⟩ := List.of_mem_zip h
  have missing : "link_attributes" ∉ p.keys := by simpa using absent
  rw [eq] at all
  exact ⟨fun bad => missing (bad ▸ hk),all _ ht⟩

def merge (a b : List (String × String)) :=
  a.filter (fun x => !(b.map Prod.fst).contains x.1) ++ b

theorem composed (ok : check r = true) :
    Safe (merge (entries r.options) (entries r.extensions)) ∧
    r.inner = r.owner ∧ r.accepts ∈ r.ancestors ∧ r.outer ∈ r.published := by
  simp only [check,Bool.and_eq_true,List.contains_iff_mem,beq_iff_eq] at ok
  obtain ⟨⟨⟨⟨⟨⟨a,b⟩,eq⟩,base⟩,_⟩,_⟩,out⟩ := ok
  refine ⟨?_,eq.symm,base,out⟩
  intro x h
  rcases List.mem_append.mp h with h|h
  · exact safe a x (List.mem_filter.mp h).1
  · exact safe b x h

theorem normal {V : Type} {v w : V} {has : V → String → Prop}
    {html : List (String × String) → V → Prop}
    {md : V → List (String × String) → V → Prop}
    (ok : check r = true)
    (innerAPI : ∀ v, Safe (entries r.options) → html (entries r.options) v → has v r.owner)
    (outerAPI : ∀ v w, has v r.owner → r.accepts ∈ r.ancestors →
      Safe (merge (entries r.options) (entries r.extensions)) →
      md v (entries r.extensions) w → has w r.outer)
    (build : html (entries r.options) v) (wrap : md v (entries r.extensions) w) :
    ∃ ty ∈ r.published, has w ty := by
  obtain ⟨safeBoth,_,base,out⟩ := composed ok
  refine ⟨_,out,outerAPI _ _ (innerAPI _ (safe ?_) build) base safeBoth wrap⟩
  simp only [check,Bool.and_eq_true] at ok
  exact ok.1.1.1.1.1.1
#print axioms normal

-- Preserve the type of the selected object as well as the existence
-- guaranteed by Renderer.ready. A factory may allocate a fresh object.
def Typed (P : Nat → Prop) : Renderer.Cell → Prop
  | .direct id => P id
  | .factory make => P (make ())
  | .foreign => False

theorem selected {P : Nat → Prop} (start : Typed P first)
    (all : ∀ x ∈ writes, Typed P x) :
    ∃ id, Renderer.resolve (Renderer.lastWrite first writes) = some id ∧ P id := by
  have keeps : Typed P (Renderer.lastWrite first writes) := by
    induction writes generalizing first with
    | nil => exact start
    | cons a xs ih =>
      exact ih (first:=a) (all _ (by simp)) (fun x h => all x (by simp [h]))
  generalize Renderer.lastWrite first writes = cell at *
  cases cell <;> simp_all [Renderer.resolve,Typed]

#print axioms selected
-- Direct objects do not implement call, so the fallback reads again.
def twoReads : Renderer.Cell → Renderer.Cell → Option Nat
  | .factory f, _ => some (f ())
  | .direct _, .direct id => some id
  | _, _ => none

theorem stable (h : Typed P c) :
    ∃ id, twoReads c c = some id ∧ P id := by
  cases c <;> simp_all [Typed,twoReads]

theorem changed :
    ∃ a b, Typed (fun _ => True) a ∧ Typed (fun _ => True) b ∧ twoReads a b = none :=
  ⟨.direct 0,.factory (fun _ => 1),trivial,trivial,rfl⟩
#print axioms stable
#print axioms changed
end RendererBuild

def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List RendererBuild.Row)
    | throw (IO.userError "bad profiles")
  IO.println (toJson (rows.map RendererBuild.check)).compress
