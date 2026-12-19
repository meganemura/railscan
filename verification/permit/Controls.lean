import Permit
namespace Permit.Controls

-- Numeric keys index an independently pinned array of full tuples.
structure Observation where
  key : Nat
  certified : Bool
  clear : Bool
  symbol : Bool

def accounted (required : List Nat) (rows : List Observation) : Bool :=
  decide (required ≠ []) && required.all fun k => rows.any fun r => r.key == k

def gate (complete : Bool) (pending : Nat) (required : List Nat)
    (rows : List Observation) : Bool :=
  complete && decide (pending = 0) && accounted required rows &&
  rows.all (fun r => r.certified && r.clear && r.symbol)

theorem necessary {complete pending required rows}
    (ok : gate complete pending required rows = true) :
    complete = true ∧ pending = 0 ∧
    ∀ k ∈ required, ∃ r ∈ rows, r.key = k ∧ r.certified = true ∧
      r.clear = true ∧ r.symbol = true := by
  obtain ⟨pre, all⟩ := Bool.and_eq_true_iff.mp ok
  obtain ⟨head, inventory⟩ := Bool.and_eq_true_iff.mp pre
  obtain ⟨done, noneLeft⟩ := Bool.and_eq_true_iff.mp head
  refine ⟨done, of_decide_eq_true noneLeft, ?_⟩
  intro k hk
  obtain ⟨r, hr, key⟩ := List.any_eq_true.mp
    (List.all_eq_true.mp (Bool.and_eq_true_iff.mp inventory).2 k hk)
  obtain ⟨checks, arg⟩ := Bool.and_eq_true_iff.mp (List.all_eq_true.mp all r hr)
  obtain ⟨cert, clear⟩ := Bool.and_eq_true_iff.mp checks
  exact ⟨r, hr, eq_of_beq key, cert, clear, arg⟩

#print axioms necessary
end Permit.Controls
