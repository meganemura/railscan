import Interval

namespace Mutable.Interval.Repair
open Observer

-- Independent lowering for the sealed 1522 fefa1cac repair_shop controls.
-- tap receives the original object, the loop in case 3 has exactly one
-- iteration, and b.first in case 4 refers to the original a throughout.
def paths (negative : Bool) : List (List Op) :=
  [[.edit false (.splice 1 0 [.outside,.fresh true]),.edit false (.splice 1 1 [])],
   [.copy true false,.edit true (.push .outside),.edit true (.pop 1)],
   [.edit false (.splice 4 1 [.fresh true]),.edit false (.splice 1 3 [])],
   [.copy true false,.alloc true [.fresh true],.ifLength true 1 true (.push .outside)],
   [.copy true false,.edit true (.push .outside),.edit true (.pop (if negative then 0 else 1))]]

structure Row where
  observed : List Tag
  state : Snapshot
  typed : Bool

def rowOK (ops : List Op) (r : Row) :=
  decide (final ops = r.observed) && agrees r.state (final ops) &&
    decide (retain ops = r.typed)

def validates : List (List Op) → List Row → Bool
  | [], [] => true
  | p::ps, r::rs => rowOK p r && validates ps rs
  | _, _ => false

def permit (required : List (List Op)) (rows : List Row) :=
  !required.isEmpty && validates required rows && rows.all Row.typed

theorem retained {ps rs} (ok : validates ps rs = true) (typed : rs.all Row.typed = true) :
    ps.all retain = true := by
  induction ps generalizing rs with
  | nil => rfl
  | cons p ps ih =>
    cases rs with
    | nil => simp [validates] at ok
    | cons r rs =>
      simp only [validates,rowOK,List.all_cons,Bool.and_eq_true_iff,decide_eq_true_eq] at ok typed ⊢
      exact ⟨ok.1.2.trans typed.1,ih ok.2 typed.2⟩

theorem rename {ps rs v ops n id src dest} {sites : Fin n → Flow.Site}
    (ok : permit ps rs = true) (path : ops ∈ ps) (seen : v ∈ final ops)
    (edits : Flow.Safe id src dest sites) (loc : Tag → Fin n)
    (bound : (sites (loc .token)).edited = true) :
    Flow.old (sites (loc v)) = some id ∧ Flow.new dest (sites (loc v)) = some id := by
  obtain ⟨head,typed⟩ := Bool.and_eq_true_iff.mp ok
  have all := retained (Bool.and_eq_true_iff.mp head).2 typed
  have ne : ps ≠ [] := by intro h; simp [h] at path
  have yes : check ps ps true = true := by simp [check,ne,all]
  exact Mutable.rename yes path seen edits loc bound

#print axioms rename
end Mutable.Interval.Repair
