import Requests
namespace Outcomes

-- Each tag represents a normal exit under the corresponding dispatch premise.
def contract : String → Option String
  | "string" | "StringProtocol.to_s" | "Array.join" | "Enumerable.map.join" | "ActiveRecord.pluck.join" => some "::String"
  | "Rails.public_path.join" => some "::Pathname"
  | "boolean" | "BooleanEquality" | "BooleanNegation" | "NilPredicate"
  | "Relation.exists?" | "Relation.any?" | "Relation.empty?" => some "bool"
  | "integer" | "Relation.count" | "IntegerProtocol.to_i" => some "::Integer"
  | _ => none

def infer (available exits : List String) : Option String := do
  let first ← exits.head?
  let t ← contract first
  if exits.all (fun op => available.contains op && contract op == some t)
    then some t else none

theorem covers {a xs t} (ok : infer a xs = some t) {op} (mem : op ∈ xs) :
    op ∈ a ∧ contract op = some t := by
  unfold infer at ok
  cases xs with
  | nil => contradiction
  | cons x rest =>
    cases h : contract x <;> simp [h] at ok
    rcases List.mem_cons.mp mem with eq | tail
    · subst op; exact ⟨ok.1.1, h.trans (congrArg some ok.2)⟩
    · rw [← ok.2]; exact ok.1.2 op tail

structure Batch where
  prior : Requests.Batch
  available : List String
  exits : List (List String)
  actual : List (String × Option String)
  deriving Lean.FromJson

def extend (a : List String) (s : Requests.Site) (xs : List String) :=
  (s.id, if xs.isEmpty then Requests.derive s else infer a xs)

def check (b : Batch) : Bool :=
  Requests.check b.prior &&
  decide (b.exits.length = b.prior.sites.length) &&
  decide (b.prior.sites.zipWith (extend b.available) b.exits = b.actual) &&
  (b.prior.actual.zip b.actual).all (fun (p,q) => p.2.isNone || p == q)

theorem evidence {b : Batch} (ok : check b = true) {id t}
    (seen : (id,some t) ∈ b.actual) :
    Requests.check b.prior = true ∧
    ∃ s xs, (s,xs) ∈ b.prior.sites.zip b.exits ∧ s.id = id ∧
      ((xs = [] ∧ Requests.derive s = some t) ∨
       (xs ≠ [] ∧ ∀ op ∈ xs, op ∈ b.available ∧ contract op = some t)) := by
  simp only [check, Bool.and_eq_true, decide_eq_true_eq] at ok
  refine ⟨ok.1.1.1, ?_⟩
  rw [← ok.1.2, ← List.map_uncurry_zip_eq_zipWith] at seen
  obtain ⟨⟨s,xs⟩,mem,eq⟩ := List.mem_map.mp seen
  change extend b.available s xs = (id,some t) at eq
  simp only [extend,Prod.mk.injEq] at eq
  refine ⟨s,xs,mem,eq.1,?_⟩
  cases xs with
  | nil => exact .inl ⟨rfl,eq.2⟩
  | cons x xs => exact .inr ⟨by simp, fun _ h => covers eq.2 h⟩

#print axioms evidence
#print axioms covers
end Outcomes
open Lean
def main (args : List String) : IO Unit := do
  let [file] := args | throw (IO.userError "batches")
  let qs ← IO.ofExcept (fromJson? (α := List Outcomes.Batch) (← IO.ofExcept (Json.parse (← IO.FS.readFile file))))
  IO.println (toJson (qs.map Outcomes.check)).compress
