import Containers
open Lean
namespace DocumentArray
-- The pair order does not affect these bounds. Mutation and custom coercions
-- are outside this relation.
def coerce : Json → List Json
  | .null => []
  | .arr xs => xs.toList
  | .obj m => m.toList.map fun (k,v) => .arr #[.str k,v]
  | x => [x]

def entries (env : Option Json) (db : Json) :=
  match env with
  | some d => Containers.wrap d
  | none => coerce db

def object : Json → Bool
  | .obj _ => true
  | _ => false

theorem objects (d : Json) :
    (coerce d).filter object = match d with
      | .arr xs => xs.toList.filter object
      | _ => [] := by
  cases d <;> try rfl
  rename_i m
  simp [coerce,List.filter_eq_nil_iff,object]
  rintro _ _ _ _ rfl
  rfl

theorem origin {normalize : Json → Option α} {make : α → β}
    (guard : ∀ x y, normalize x = some y → object x = true)
    (out : v ∈ ((entries env db).filterMap normalize).map make) :
    ∃ x y, x ∈ entries env db ∧ object x = true ∧ normalize x = some y ∧ v = make y ∧
      (env = some x ∨ ∃ xs, (env = some (.arr xs) ∨ (env = none ∧ db = .arr xs)) ∧ x ∈ xs.toList) := by
  obtain ⟨y,hy,rfl⟩ := List.mem_map.mp out
  obtain ⟨x,hx,eq⟩ := List.mem_filterMap.mp hy
  have ok := guard x y eq
  refine ⟨x,y,hx,ok,eq,rfl,?_⟩
  cases env with
  | none =>
    have h : x ∈ (coerce db).filter object := List.mem_filter.mpr ⟨hx,ok⟩
    rw [objects] at h
    cases db <;> try cases h
    exact .inr ⟨_,.inr ⟨rfl,rfl⟩,(List.mem_filter.mp h).1⟩
  | some d =>
    cases d <;> simp [entries,Containers.wrap] at hx <;> first
      | exact .inl (congrArg some hx.symm)
      | exact .inr ⟨_,.inl rfl,by simpa using hx⟩

example (m) : entries (some (.obj m)) .null = [.obj m] := rfl
example : entries (some .null) (.arr #[.bool true]) = [.null] := rfl
example : (coerce (.arr #[.null,.null])).length ≠ 1 := by decide
#print axioms objects
#print axioms origin
end DocumentArray

namespace DocumentArray
inductive Shape where
  | many
  | one
  deriving Lean.FromJson

def fits (s : Shape) (xs : List Json) : Prop :=
  match s with
  | .many => True
  | .one => xs.length = 1

def accepted : Shape → Bool
  | .many => true
  | .one => false

theorem exactShape : accepted s = true ↔ ∀ d : Json, fits s (coerce d) := by
  cases s with
  | many => simp [accepted,fits]
  | one =>
    constructor
    · intro h; cases h
    · intro h; cases h (.arr #[.null,.null])

theorem upper {normalize : Json → Option α} {make : α → β}
    (guard : ∀ x y, normalize x = some y → object x = true) (xs : List Json) :
    ((xs.filterMap normalize).map make).length ≤ (xs.filter object).length := by
  rw [List.length_map]
  induction xs with
  | nil => exact Nat.le_refl 0
  | cons x xs ih =>
    cases eq : normalize x with
    | none =>
      cases h : object x <;> simp [eq,h] <;> omega
    | some y => simpa [List.filterMap_cons,eq,guard x y eq] using ih
#print axioms exactShape
#print axioms upper
end DocumentArray

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let shapes ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List DocumentArray.Shape))
  IO.println (Lean.toJson (shapes.map DocumentArray.accepted)).compress
