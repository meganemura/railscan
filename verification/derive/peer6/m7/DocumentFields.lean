import DocumentCore
open Lean DocumentArray
namespace DocumentFields

def texts (xs : List Json) := ∀ x ∈ xs, ∃ t, x = Json.str t

def choose (hosts host : Json) :=
  match hosts with
  | .null | .bool false => host
  | _ => hosts

def attributes (a : Json) (stringify : Json → Json) : Option (List Json) :=
  match a with
  | .null => none
  | x => some ((coerce x).map stringify)

theorem mapped {f : Json → Json} (api : ∀ x, ∃ t, f x = .str t) (xs : List Json) :
    texts (xs.map f) := by
  intro x h
  obtain ⟨y,_,rfl⟩ := List.mem_map.mp h
  exact api y

theorem hosts {normalize : Json → Json} (api : ∀ x, ∃ t, normalize x = .str t)
    (pred : Json → Bool) (plural singular : Json) :
    texts (((coerce (choose plural singular)).map normalize).filter pred) := by
  intro x h
  exact mapped api _ x (List.mem_filter.mp h).1

theorem fields {f : Json → Json} (api : ∀ x, ∃ t, f x = .str t)
    (normal : attributes x f = some xs) : texts xs := by
  cases x <;> simp [attributes] at normal <;> subst xs <;> exact mapped api _

-- Ruby Array#& preserves an element from the left after comparing it with
-- a right-hand element; do not infer its type from the right alone.
theorem constructed {f : Json → Json} (api : ∀ x, ∃ t, f x = .str t)
    (fallback : texts permitted)
    (left : ∀ y ∈ result, y ∈ (attributes x f).getD permitted) : texts result := by
  intro y h
  have mem := left y h
  cases eq : attributes x f with
  | none => rw [eq] at mem; exact fallback y mem
  | some xs => rw [eq] at mem; exact fields api eq y mem

example : choose (.bool false) (.str "fallback") = .str "fallback" := rfl
example : choose (.arr #[]) (.str "fallback") = .arr #[] := rfl
#print axioms hosts
#print axioms fields
#print axioms constructed
end DocumentFields

namespace DocumentFields
structure Row where
  key : String
  values : List Json
  frozen : Bool
  deriving Lean.FromJson

def isText : Json → Bool
  | .str _ => true
  | _ => false

def check (r : Row) (decoded : String × String) :=
  r.key == decoded.1 && decoded.2 == "::Array[::String]" &&
    r.frozen && !r.values.isEmpty && r.values.all isText

theorem checked (h : check r d = true) :
    r.key = d.1 ∧ d.2 = "::Array[::String]" ∧ r.frozen = true ∧ texts r.values := by
  simp only [check,Bool.and_eq_true,beq_iff_eq,List.all_eq_true] at h
  refine ⟨h.1.1.1.1,h.1.1.1.2,h.1.1.2,?_⟩
  intro x hx
  have e := h.2 x hx
  cases x <;> simp [isText] at e ⊢
#print axioms checked
end DocumentFields

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson?
    (α := List (DocumentFields.Row × (String × String))))
  IO.println (Lean.toJson (cases.map fun (r,d) => DocumentFields.check r d)).compress
