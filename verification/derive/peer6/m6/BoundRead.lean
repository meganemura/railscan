import ParamConnection
open Body RecordHeap
namespace BoundRead

theorem exactValue {c : Param.Certificate} (ok : Param.accepts c = true)
    (i h st n) : run (reader i h c.key) (n+3) c.ir st =
      (.normal (readColumn (h.objects i)),st) := by
  simp [Param.accepts] at ok
  rw [Param.shape ok.1,Param.reduction]
  simp [reader,Param.observe]

theorem precise {c : Param.Certificate} (ok : Param.accepts c = true)
    (i h st n v post) :
    Allows (reader i h c.key) (n+3) c.ir st (.normal v) post ↔
      v = readColumn (h.objects i) ∧ post = st := by
  simp [Allows,exactValue ok,eq_comm]

theorem narrow {c : Param.Certificate} (ok : Param.accepts c = true)
    {i h sc} (valid : Valid sc h) (nn : sc.notNull = true) (live : Synced h i)
    (st n) : ∃ x, Allows (reader i h c.key) (n+3) c.ir st (.normal (.str x)) st := by
  have ne := syncedNonNil valid nn live
  cases eq : (h.objects i).column with
  | none => simp [readColumn,eq] at ne
  | some x => exact ⟨x,(precise ok ..).2 ⟨by simp [readColumn,eq],rfl⟩⟩

theorem invalidate {c : Param.Certificate} (ok : Param.accepts c = true)
    {i h} (live : Synced h i) (st n) :
    let changed := put h i (assign (h.objects i) none)
    (changed.objects i).persisted = true ∧
    Allows (reader i changed c.key) (n+3) c.ir st (.normal .null) st := by
  dsimp
  refine ⟨?_,(precise ok ..).2 ⟨?_,rfl⟩⟩ <;> simp [put,assign,readColumn,live.1]
end BoundRead
#print axioms BoundRead.precise
#print axioms BoundRead.narrow
#print axioms BoundRead.invalidate
