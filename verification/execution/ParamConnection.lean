import RecordHeap
import Param

open Body RecordHeap
namespace ParamConnection

theorem contractFor (i h k s) : Param.contract (reader i h k) k s := by
  intro v post returned
  simp [reader] at returned
  obtain ⟨rfl,rfl⟩ := returned
  cases hx : (h.objects i).column <;> simp [Param.fits,readColumn,hx]

theorem connected {c : Param.Certificate} {s i h fuel v post}
    (ok : Param.accepts c = true)
    (out : Body.Allows (reader i h c.key) fuel c.ir s (.normal v) post) :
    c.signature = "() -> (::String | nil)" ∧ Param.fits v :=
  Param.linked ok (contractFor i h c.key s) out

end ParamConnection

#print axioms ParamConnection.contractFor
#print axioms ParamConnection.connected
