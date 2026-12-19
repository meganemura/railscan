import Lean.Data.Json
open Lean
namespace ClassChoice

structure Branch where
  owner : String
  applicable : List (List String)
  deriving FromJson

structure Row where
  kinds : List String
  branches : List Branch
  deriving FromJson

def shape (k : String) := [k,k ++ "::_Unsaved"]

def check (r : Row) :=
  !r.kinds.isEmpty && decide r.kinds.Nodup && r.kinds == r.branches.map Branch.owner &&
  r.branches.all fun b => !b.applicable.isEmpty && b.applicable.all (· == shape b.owner)

theorem total (ok : check r = true) (member : k ∈ r.kinds) :
    ∃ b ∈ r.branches, b.owner = k ∧ b.applicable ≠ [] ∧
      ∀ result ∈ b.applicable, result = shape k := by
  simp only [check,Bool.and_eq_true,beq_iff_eq,List.all_eq_true] at ok
  rw [ok.1.2] at member
  obtain ⟨b,m,eq⟩ := List.mem_map.mp member
  subst k
  obtain ⟨nonempty,results⟩ := ok.2 _ m
  exact ⟨b,m,rfl,by simpa using nonempty,results⟩

theorem normal {V : Type} {has : V → String → Prop} {v : V}
    (ok : check r = true) (member : b ∈ r.branches)
    (overload : ts ∈ b.applicable) (api : ∀ ty ∈ ts, has v ty) :
    b.owner ∈ r.kinds ∧ has v b.owner ∧ has v (b.owner ++ "::_Unsaved") := by
  simp only [check,Bool.and_eq_true,beq_iff_eq,List.all_eq_true] at ok
  rw [(ok.2 b member).2 _ overload] at api
  rw [ok.1.2]
  exact ⟨List.mem_map_of_mem member,api _ (by simp [shape]),api _ (by simp [shape])⟩
#print axioms total
#print axioms normal
end ClassChoice
def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List ClassChoice.Row)
    | throw (IO.userError "bad choices")
  IO.println (toJson (rows.map ClassChoice.check)).compress
