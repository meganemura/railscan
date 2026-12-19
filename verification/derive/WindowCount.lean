import Lean.Data.Json
namespace CountWindow
inductive Value
| hydrator
| integer (n : Int)
| boolean (b : Bool)
| other

-- A successful grouped COUNT(*) decoded as an Integer. Zero also
-- covers an unmatched story. No claim about actual partition membership.
inductive Size : Value → Prop
| missed : Size (.integer 0)
| hit (count : Nat) : Size (.integer count)

inductive Offset : Value → Prop
| start : Offset (.integer 0)
| step {n k : Int} : Offset (.integer n) → Size (.integer k) → Offset (.integer (n+k))

theorem nonneg {x} (h : Size x) : ∃ n, x = .integer n ∧ 0 ≤ n := by
  cases h with
  | missed => exact ⟨0,rfl,by decide⟩
  | hit k => exact ⟨k,rfl,Int.natCast_nonneg k⟩

theorem prefixBound {x} (h : Offset x) : ∃ n, x = .integer n ∧ 0 ≤ n := by
  induction h with
  | start => exact ⟨0,rfl,by decide⟩
  | @step n k _ size ih =>
    obtain ⟨a,ha,pa⟩ := ih
    obtain ⟨b,hb,pb⟩ := nonneg size
    cases ha
    cases hb
    exact ⟨_,rfl,Int.add_nonneg pa pb⟩

inductive New : Value → Value → Value → Prop
| mk {off sz} : Offset off → Size sz → New .hydrator off sz

def zero : Value → Value
| .integer n => .boolean (n == 0)
| _ => .other

theorem signature {h o s} (call : New h o s) :
    h = .hydrator ∧ ∃ n k, o = .integer n ∧ s = .integer k ∧
    0 ≤ n ∧ 0 ≤ k ∧ zero s = .boolean (k == 0) := by
  cases call with
  | mk off size =>
    obtain ⟨n,rfl,hn⟩ := prefixBound off
    obtain ⟨k,rfl,hk⟩ := nonneg size
    exact ⟨rfl,n,k,rfl,rfl,hn,hk,rfl⟩

def depends := ["sql_count","adapter_integer","projection_preserved","html_route",
                "iteration_state","constructor_closed","target"]
def groups := [depends, depends ++ ["size_stable","integer_zero"]]
def emit (cut : List String) := groups.map fun ds => ds.all fun d => !cut.contains d

theorem withdraw {cut d} (h : d ∈ depends) (revoked : d ∈ cut) :
    emit cut = [false,false] := by
  have bad : (depends.all fun k => !cut.contains k) = false := by
    apply Bool.eq_false_iff.mpr
    intro ok
    simp at ok
    exact ok d h revoked
  simp only [emit,groups,List.map_cons,List.map_nil,List.all_append,bad,Bool.false_and]
#print axioms signature
#print axioms withdraw
end CountWindow
open CountWindow Lean
def main (cut : List String) : IO Unit :=
  IO.println (toJson (emit cut,groups)).compress
