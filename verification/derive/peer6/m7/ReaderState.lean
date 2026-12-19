import ConstructorReturnCore
namespace ReaderState
open ConstructorReturn

structure Field where
  owner : String
  name : String
  base : String
  projected : String
  optional : Bool
  deriving Lean.FromJson

def check (f : Field) :=
  !f.name.isEmpty && !f.base.isEmpty && f.optional && f.projected == f.base

inductive Guard where
  | maybe | present
  deriving DecidableEq
inductive Event (V : Type) where
  | preserve | save | observe | write (v : Option V) | havoc

def update : Guard → Event V → Guard
  | g, .preserve => g
  | _, .observe | _, .write (some _) => .present
  | _, _ => .maybe

def fits (base : V → Prop) (g : Guard) (v : Option V) :=
  match v with
  | none => g = Guard.maybe
  | some x => base x

inductive Step (base : V → Prop) : Option V → Event V → Option V → Prop where
  | preserve : Step base x .preserve x
  | save : fits base .maybe y → Step base x .save y
  | observe : Step base (some x) .observe (some x)
  | write : fits base .maybe y → Step base x (.write y) y
  | havoc : fits base .maybe y → Step base x .havoc y

inductive Trace (base : V → Prop) : Option V → List (Event V) → Option V → Prop where
  | nil : Trace base x [] x
  | more : Step base x e y → Trace base y es z → Trace base x (e::es) z

theorem wrote {base : V → Prop} {y g} (h : fits base .maybe y) :
    fits base (update g (.write y)) y := by
  cases y <;> simp_all [fits,update]

theorem invariant {base : V → Prop} {x es y g} (run : Trace base x es y)
    (start : fits base g x) : fits base (es.foldl update g) y := by
  induction run generalizing g with
  | nil => exact start
  | more step _ ih =>
    apply ih
    cases step with
    | preserve | observe => exact start
    | save h | havoc h => exact h
    | write h => exact wrote h


example : Trace (fun _ : Nat => True) (some 1) [.observe,.save] none :=
  .more .observe (.more (.save (y:=none) (by simp [fits])) .nil)
structure Edge where
  contract : Contract
  name : String
  cases : List Field
  deriving Lean.FromJson

def linked (e : Edge) :=
  ConstructorReturn.check e.contract &&
  e.cases.map Field.owner == e.contract.result &&
  e.cases.all fun f => check f && f.name == e.name

theorem selectField {e : Edge} (ok : linked e = true) (member : k ∈ e.contract.result) :
    ∃ f ∈ e.cases, check f = true ∧ f.owner = k ∧ f.name = e.name := by
  simp only [linked,Bool.and_eq_true,beq_iff_eq,List.all_eq_true] at ok
  rw [← ok.1.2] at member
  obtain ⟨f,h,eq⟩ := List.mem_map.mp member
  exact ⟨f,h,(ok.2 f h).1,eq,(ok.2 f h).2⟩

#print axioms selectField
theorem joined {m : Machine S Obj} {e : Edge} {s calls y t}
    (ok : linked e = true) (run : Run m e.contract s calls y t)
    (has : Obj → String → Prop)
    (alloc : ∀ k a x b, m.alloc k a x b → has x k)
    (writer : ∀ x a z b, m.writer x a z b → z = x)
    (meaning : String → V → Prop) (read : Obj → S → Option V)
    (state : ∀ f ∈ e.cases, has y f.owner →
      fits (meaning f.base) .maybe (read y t)) :
    ∃ f ∈ e.cases, has y f.owner ∧ f.name = e.name ∧ f.optional = true ∧
      ∀ es v, Trace (meaning f.projected) (read y t) es v →
        fits (meaning f.projected) (es.foldl update .maybe) v := by
  have link := ok
  simp only [linked,Bool.and_eq_true] at link
  obtain ⟨k,member,ty⟩ := (sound link.1.1 run has alloc writer).1
  obtain ⟨f,inside,h,eq,name⟩ := selectField ok member
  rw [← eq] at ty
  simp only [check,Bool.and_eq_true,beq_iff_eq] at h
  refine ⟨f,inside,ty,name,h.1.2,fun _ _ tr => invariant tr ?_⟩
  rw [h.2]
  exact state f inside ty
#print axioms joined
end ReaderState
open Lean
def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List ReaderState.Edge)
    | throw (IO.userError "bad field")
  IO.println (toJson (rows.map ReaderState.linked)).compress
