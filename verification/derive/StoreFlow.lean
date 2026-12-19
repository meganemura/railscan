import Lean.Data.Json
namespace StoreFlow
-- Distinguish a missing row from a stored SQL NULL.
abbrev DB := String → Option (Option Int)
inductive Val where
| nilV | int (n : Int) | float (x : Float) | yes
open Val

def decode : Option Int → Val
| none => nilV
| some n => int n

def read (s : DB) (k : String) := decode ((s k).getD none)
def update (s : DB) (k : String) (v : Option Int) : DB :=
  fun j => if j = k then some v else s j

-- SQL addition propagates NULL. This abstraction requires no overflow.
def plus (s : DB) (k : String) (d : Int) : Option Int :=
  match s k with
  | none => some d
  | some x => x.map (· + d)

inductive Step : DB → String → Val → DB → Prop
| put (s k v) : Step s k yes (update s k v)
| incr (s k d) : Step s k (decode (plus s k d)) (update s k (plus s k d))

def tag : Val → String
| nilV => "nil"
| int _ => "::Integer"
| float _ => "::Float"
| yes => "true"

def nullable := ["::Integer","nil"]
def fallback : Val → Val
| nilV => float 0.5
| v => v

theorem unchanged {s k v t j} (op : Step s k v t) (other : j ≠ k) :
    read t j = read s j := by
  cases op <;> simp [read,update,other]

theorem returns {s k v t} (op : Step s k v t) :
    (v = yes ∨ v = read t k) ∧ tag (read t k) ∈ nullable := by
  cases op with
  | put x => cases x <;> simp [read,update,decode,tag,nullable]
  | incr d =>
    cases plus s k d <;> simp [read,update,decode,tag,nullable]

theorem counter (s : DB) (k : String) (d : Int) :
    tag (decode (plus s k d)) ∈ nullable := by
  cases plus s k d <;> simp [decode,tag,nullable]

theorem cached (s : DB) (k : String) :
    tag (fallback (read s k)) ∈ ["::Integer","::Float"] := by
  unfold read
  cases (s k).getD none <;> simp [fallback,decode,tag]

example : plus (fun _ => some none) "a" 1 = none := by rfl
example : plus (fun _ => none) "a" 1 = some 1 := by rfl
end StoreFlow
#print axioms StoreFlow.unchanged
#print axioms StoreFlow.returns
#print axioms StoreFlow.counter
#print axioms StoreFlow.cached
def main : IO Unit :=
  IO.println (Lean.toJson [StoreFlow.nullable,["::Integer","::Float"],["true"]]).compress
