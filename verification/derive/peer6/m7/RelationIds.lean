import Lean.Data.Json
open Lean
namespace RelationIds

structure Row where
  model : String
  key : String
  nullable : Bool
  readType : String
  relation : String
  general : String
  fresh : String
  deriving FromJson

def check (r : Row) :=
  r.key == "id" && !r.nullable && r.readType == "::Integer" &&
  r.relation == r.model ++ "::ActiveRecord_Relation" &&
  r.general == "::Array[::Integer?]" && r.fresh == "::Array[::Integer]"

abbrev Id := Option Int
inductive Query where
  | database (ids : List Int)
  | loaded (ids : List Id)
  | empty

def values : Query → List Id
  | .database ids => ids.map some
  | .loaded ids => ids
  | .empty => []

def Fits (ty : String) (xs : List Id) :=
  ty = "::Array[::Integer?]" ∨ (ty = "::Array[::Integer]" ∧ none ∉ xs)

theorem sync (ok : check r = true) (q : Query) : Fits r.general (values q) := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
  exact .inl ok.1.2

theorem database (ok : check r = true) (xs : List Int) :
    Fits r.fresh (values (.database xs)) := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
  exact .inr ⟨ok.2,by simp [values]⟩

theorem loaded (ok : check r = true) (xs : List Id) :
    Fits r.fresh (values (.loaded xs)) ↔ none ∉ xs := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
  simp [Fits,ok.2,values]

structure Inputs where
  editors : String
  readers : String
  active : String
  deriving FromJson

def inputs (r : Row) (a : Inputs) :=
  check r && a.editors == r.general && a.readers == r.fresh && a.active == r.relation

def selected (everyone : Bool) (db readers : List Int) :=
  if everyone then values (.database db) else readers.map some

-- Extensional finite sets. The editor path may carry nil into the union.
def member (editors : List Id) (everyone : Bool) (db readers : List Int) (v : Id) :=
  v ∈ editors ∨ v ∈ selected everyone db readers

theorem unionNil (editors : List Id) (everyone : Bool) (db readers : List Int) :
    member editors everyone db readers none ↔ none ∈ editors := by
  cases everyone <;> simp [member,selected,values]

theorem constructors (ok : inputs r a = true) (editors : List Id) (everyone : Bool)
    (db readers : List Int) : Fits a.editors editors ∧ Fits a.readers (selected everyone db readers) := by
  simp only [inputs,Bool.and_eq_true,beq_iff_eq] at ok
  obtain ⟨⟨⟨good,e⟩,rd⟩,_⟩ := ok
  rw [e,rd]
  refine ⟨sync good (.loaded editors),?_⟩
  cases everyone
  · exact database good readers
  · exact database good db
#print axioms sync
#print axioms loaded
#print axioms constructors
#print axioms unionNil
end RelationIds

def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>=
    fromJson? (α := List (RelationIds.Row × Option RelationIds.Inputs))
    | throw (IO.userError "bad rows")
  IO.println (toJson (rows.map fun (r,a) => match a with
    | none => RelationIds.check r
    | some x => RelationIds.inputs r x)).compress
