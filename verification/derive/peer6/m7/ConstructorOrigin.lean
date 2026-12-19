import ConstructorSetCore
open Lean ConstructorSet
namespace ConstructorOrigin
structure Origin where
  row : Row
  poly : Bool
  table : Bool
  delegatedBuilder : Bool
  deriving FromJson

def aligned (s : Source) (p d : Bool) : Bool :=
  match s with
  | .plain => !p && !d
  | .poly => p && !d
  | .delegated => p && d
  | .unknown => false

def check (o : Origin) :=
  aligned o.row.source o.poly o.delegatedBuilder &&
  o.table == !o.poly &&
  o.row.present == (o.table || (o.delegatedBuilder && decide (o.row.method = .build))) &&
  ConstructorSet.check o.row

theorem origins {o : Origin} (ok : ConstructorOrigin.check o = true) :
    (o.table = true ↔ o.poly = false) ∧
    (o.row.present = true ↔ Produced o.poly o.delegatedBuilder o.row.method) ∧
    (o.poly = true → o.row.present = true → o.table = false ∧
      o.delegatedBuilder = true ∧ o.row.method = .build) := by
  simp only [ConstructorOrigin.check,Bool.and_eq_true,beq_iff_eq] at ok
  obtain ⟨⟨⟨h,t⟩,_⟩,valid⟩ := ok
  have facts : Matches o.row.source o.poly o.delegatedBuilder := by
    cases e : o.row.source <;> cases p : o.poly <;> cases d : o.delegatedBuilder <;>
      simp [e,p,d,aligned] at h <;> constructor
  have eq := exactSet valid facts
  refine ⟨by simp [t],eq,?_⟩
  intro p visible
  have seen := eq.mp visible
  simp [Produced,p] at seen
  exact ⟨by simp [t,p],seen⟩
#print axioms origins
end ConstructorOrigin

def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List ConstructorOrigin.Origin)
    | throw (IO.userError "bad rows")
  IO.println (toJson (rows.map ConstructorOrigin.check)).compress
