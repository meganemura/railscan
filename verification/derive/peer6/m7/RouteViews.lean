import Lean.Data.Json
import RouteDomain
open RouteDomain
namespace RouteViews
structure Row where
  owner : String
  name : String
  origin : String
  before : List String
  after : List String
  deriving Lean.FromJson

def branch (input : String) :=
  "(" ++ input ++ " book) ?{ (::ActionView::Helpers::TagHelper::TagBuilder) -> untyped } -> ::ActiveSupport::SafeBuffer"

def checkRow (r : Row) :=
  r.owner == r.origin && r.name == "book_toc_tag" &&
  r.before == [branch "untyped"] && r.after == branch "::Book" :: r.before

def checkAll (domain : List String) (rows : List Row) :=
  domain == rows.map Row.owner && domain.eraseDups == domain && rows.all checkRow

theorem projection {url : X → S → V → S → Prop} {tag : V → S → V → S → Prop}
    {book : X → Prop} {text safe : V → Prop}
    {call : String → X → S → V → S → Prop}
    (ok : checkAll domain rows = true) (member : owner ∈ domain)
    (routes : ∀ x, book x → Accepts url text x)
    (tags : ∀ u, text u → Accepts tag safe u)
    (dispatch : ∀ x, book x → ∀ s v t, call owner x s v t → Render url tag x s v t) :
    ∃ r ∈ rows, r.origin = owner ∧ r.after = branch "::Book" :: r.before ∧
      ∀ x, book x → Accepts (call owner) safe x := by
  simp only [checkAll,Bool.and_eq_true,beq_iff_eq] at ok
  rw [ok.1.1] at member
  obtain ⟨r,h,eq⟩ := List.mem_map.mp member
  have a := List.all_eq_true.mp ok.2 r h
  simp only [checkRow,Bool.and_eq_true,beq_iff_eq] at a
  refine ⟨r,h,a.1.1.1.symm.trans eq,a.2,?_⟩
  intro x b s v t e
  exact admissible routes tags x b _ _ _ (dispatch x b s v t e)

#print axioms projection
end RouteViews
open RouteViews

def main (args : List String) : IO Unit := do
  let rows ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List Row))
  let pairs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args[1]!) >>= Lean.fromJson? (α := List (String × String)))
  let domain := (pairs.map Prod.snd).mergeSort
  unless domain.length == 15 && checkAll domain rows do throw (IO.userError "views")
  for r in rows do
    if checkAll domain (rows.filter (·.owner != r.owner)) ||
       checkRow {r with after := r.before} || checkRow {r with after := r.after.take 1} ||
       checkRow {r with after := r.after.reverse} || checkRow {r with origin := ""} then
      throw (IO.userError "copy")
  IO.println rows.length
