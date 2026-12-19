import ViewKeys
import TableLiteral
open Body TableLiteral ViewKeys
namespace TableRoute

abbrev Rows := List (String × List (String × String))
def find (k : String) : Rows → Option V
  | [] => none
  | (l,row)::xs => if k = l then some (.hash false (pack V.sym V.str row)) else find k xs

theorem hit (rows : Rows) (h : k ∈ rows.map Prod.fst) :
    ∃ v, find k rows = some v ∧ hashOf sym NestedFrame.text v := by
  induction rows with
  | nil => simp at h
  | cons row xs ih =>
    rw [find]
    split
    · exact ⟨_,rfl,_,rfl,packed _ _ (fun k => ⟨k,rfl⟩) (fun s => ⟨s,rfl⟩) _⟩
    · apply ih
      simp only [List.map_cons,List.mem_cons] at h
      exact h.resolve_left (by assumption)

structure Cert where
  calls : List String
  rows : Rows
  declared : String
  forwarded : String
  table : String
  deriving Lean.FromJson

def verify (c : Cert) := !c.calls.isEmpty && c.declared == spelling c.calls &&
  c.forwarded == c.declared && c.table == tableType &&
  ViewKeys.check (c.rows.map Prod.fst) c.calls

-- Current entries may differ from the initial literals. Only required keys
-- must survive; payloads here are decoded Symbol/String pairs.
theorem eligible {current : Rows} (accepted : verify c = true) (route : Route c.calls k)
    (kept : ∀ x ∈ c.rows.map Prod.fst, x ∈ current.map Prod.fst) :
    c.declared = spelling c.calls ∧ c.forwarded = spelling c.calls ∧
    c.table = tableType ∧ ∃ v, find k current = some v ∧ hashOf sym NestedFrame.text v := by
  simp only [verify,Bool.and_eq_true,beq_iff_eq] at accepted
  exact ⟨accepted.1.1.1.2,accepted.1.1.2.trans accepted.1.1.1.2,accepted.1.2,
    hit _ (kept k (covered accepted.2 route))⟩


inductive Yield : List V → V → V → Prop
  | first : Yield (k::v::xs) k v
  | later : Yield xs k v → Yield (a::b::xs) k v

theorem blockArgs (step : Yield xs k v) (typed : pairs sym NestedFrame.text xs) :
    sym k ∧ NestedFrame.text v := by
  induction step with
  | first => exact ⟨typed.1,typed.2.1⟩
  | later _ ih => exact ih typed.2.2

example : find "removed" [] = none ∧ fits tableType (value (.table [])) :=
  ⟨rfl,initial (.table [])⟩
#print axioms eligible
#print axioms blockArgs
end TableRoute

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List TableRoute.Cert))
  IO.println (Lean.toJson (cases.map TableRoute.verify)).compress
