import ExpressionInputCore
import LeafInputCore
namespace ConstructorInventory

inductive Evidence where
  | earlier (item : ClassInput.Call)
  | simple (item : ModelKeywords.Row)
  | controller (item : LeafInput.Row)
  | documents (item : ExpressionInput.Bundle)
  | constant (item : ExpressionInput.Bundle)
  | caller (item : ExpressionInput.Bundle)
  deriving Lean.FromJson

structure Row where
  key : String
  dependencies : List String
  evidence : Evidence
  deriving Lean.FromJson

def supported (r : Row) :=
  !r.dependencies.isEmpty && match r.evidence with
  | .earlier c => c.id == r.key && ClassInput.check c
  | .simple a => ModelKeywords.check a
  | .controller a => LeafInput.check a
  | .documents a => !a.docs.isEmpty && a.docs.all (fun d =>
      ModelKeywords.check (ExpressionInput.projection a d))
  | .constant a => !a.records.isEmpty && a.name == "::String" &&
      a.recordType == "::Array[::Hash[::String, ::String | ::Array[::String]]]" &&
      ExpressionInput.nested a.records
  | .caller a => !a.callers.isEmpty &&
      a.callers.all (fun s => ModelKeywords.check ⟨[⟨"body",s⟩],a.page⟩)

structure Inventory where
  ids : List String
  rows : List Row
  deriving Lean.FromJson

def valid (i : Inventory) :=
  decide i.ids.Nodup && i.rows.map Row.key == i.ids && i.rows.all supported

theorem complete (h : valid i = true) (mem : k ∈ i.ids) :
    ∃ r ∈ i.rows, r.key = k ∧ supported r = true := by
  simp only [valid,Bool.and_eq_true,beq_iff_eq,List.all_eq_true] at h
  rw [← h.1.2] at mem
  obtain ⟨r,m,eq⟩ := List.mem_map.mp mem
  exact ⟨r,m,eq,h.2 _ m⟩

def keep (available : String → Bool) (r : Row) := r.dependencies.all available && supported r

theorem revoke (keepBefore : ∀ k, now k = true → before k = true)
    (h : keep now r = true) : keep before r = true := by
  simp only [keep,Bool.and_eq_true,List.all_eq_true] at *
  exact ⟨fun d m => keepBefore d (h.1 d m),h.2⟩

theorem invalidate {r : Row} (lost : now d = false) (m : d ∈ r.dependencies) :
    keep now r = false := by
  cases e : keep now r with
  | false => rfl
  | true =>
    simp only [keep,Bool.and_eq_true,List.all_eq_true] at e
    have h := e.1 d m
    simp [lost] at h
#print axioms invalidate
#print axioms complete
#print axioms revoke
end ConstructorInventory
open Lean
def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List ConstructorInventory.Inventory)
    | throw (IO.userError "invalid inventory")
  for inv in rows.take 1 do
    let ds := (inv.rows.flatMap ConstructorInventory.Row.dependencies).eraseDups
    let cuts := ds.map fun d => (d, inv.rows.filterMap fun r =>
      if ConstructorInventory.keep (fun k => k != d) r then none else some r.key)
    IO.println (toJson cuts).compress
  IO.println (toJson (rows.map ConstructorInventory.valid)).compress
