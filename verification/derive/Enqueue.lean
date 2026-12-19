import Lean.Data.Json
namespace Enqueue
inductive Result where
| skipped | rejected | queued (klass : String)

def tag : Result → String
| .skipped => "nil"
| .rejected => "false"
| .queued k => k

-- Contract for a normal, single-job perform_later with no block.
inductive Api (k : String) : Result → Prop
| failed : Api k .rejected
| accepted : Api k (.queued k)

inductive Exit (k : String) : Bool → Result → Prop
| early : Exit k false .skipped
| taken {r} : Api k r → Exit k true r

def types (k : String) := [k,"false","nil"]
theorem exactRange (k : String) (s : String) :
    s ∈ types k ↔ ∃ b r, Exit k b r ∧ tag r = s := by
  constructor
  · simp only [types,List.mem_cons,List.not_mem_nil,or_false]
    rintro (rfl | rfl | rfl)
    · exact ⟨true,_,.taken .accepted,rfl⟩
    · exact ⟨true,_,.taken .failed,rfl⟩
    · exact ⟨false,_,.early,rfl⟩
  · rintro ⟨b,r,h,rfl⟩
    cases h with
    | early => simp [types,tag]
    | taken a => cases a <;> simp [types,tag]
end Enqueue
#print axioms Enqueue.exactRange
def main (args : List String) : IO Unit :=
  IO.println (Lean.toJson (args.map Enqueue.types)).compress
