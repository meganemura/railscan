import Lean.Data.Json
namespace YieldExit
inductive Event where
  | resume
  | error
  | escape (ty : String)

-- Trace is the sequence of attempted yields, not the initial receiver length.
def run (present : Bool) (done : String) : List Event → Option String
  | [] => some done
  | e :: es => if present then
      match e with
      | .resume => run present done es
      | .error => none
      | .escape t => some t
    else none

theorem result (h : run p d es = some t) :
    t = d ∨ Event.escape t ∈ es := by
  induction es with
  | nil => simp [run] at h; exact .inl h.symm
  | cons e es ih =>
    cases p <;> cases e <;> simp [run] at h
    · exact (ih h).imp_right (List.mem_cons_of_mem _)
    · subst t; simp

theorem ordinary (h : run p d es = some t) (safe : ∀ x, Event.escape x ∉ es) :
    t = d := (result h).resolve_right (safe t)

theorem absent (h : run false d es = some t) : es = [] ∧ t = d := by
  cases es <;> simp [run] at h
  exact ⟨rfl,h.symm⟩

example : run true "::Integer" [.resume, .escape "::String"] = some "::String" := rfl
end YieldExit
#print axioms YieldExit.ordinary
#print axioms YieldExit.absent
