import PutCore
open Body Terminal
namespace Memo

-- A trace of all changes to one receiver's field, including exceptional paths.
inductive History (P : V → Prop) (field : String) : State → Prop
  | initial : Body.read s.heap field = .null → History P field s
  | preserve : History P field s → Body.read t.heap field = Body.read s.heap field → History P field t
  | replace : History P field s → P (Body.read t.heap field) → History P field t

theorem invariant (h : History P field s) :
    P (Body.read s.heap field) ∨ Body.read s.heap field = .null := by
  induction h with
  | initial eq => exact .inr eq
  | preserve _ eq ih => rw [eq]; exact ih
  | replace _ ok _ => exact .inl ok

def memo (field : String) (rhs : Expr) :=
  Expr.node "seq" "" [.node "or" "" [.node "field" field [],.node "put" field [rhs]]]

theorem checked (h : History P field s) (stable : Stable rhs)
    (api : ∀ n v u, Allows w n (.node "seq" "" [rhs]) s (.normal v) u → P v)
    (ok : Allows w fuel (memo field rhs) s (.normal v) t) :
    P v ∧ Body.read t.heap field = v ∧ History P field t := by
  have run := ok.1
  match fuel with
  | 0 | 1 | 2 => cases run
  | n+3 =>
    change outcome ((if (truthy (Body.read s.heap field) == true) then
        pure (Body.read s.heap field) else eval w (n+1) (.node "put" field [rhs])).run s) =
        (.normal v,t) at run
    split at run
    · rename_i hit
      cases run
      refine ⟨?_,rfl,h⟩
      rcases invariant h with yes|no
      · exact yes
      · rw [no] at hit
        cases hit
    · obtain ⟨d,u,done,rfl⟩ := Store.evalPut (field:=field) (fuel:=n+2)
        (s:=s) (w:=w) (v:=v) (post:=t) stable ⟨run,by simp⟩
      have eq : Body.read (Store.assign u field v).heap field = v := by
        simp [Store.assign,Body.read,write]
      exact ⟨api d _ u done,eq,.replace h (eq.symm ▸ api d _ u done)⟩
#print axioms checked
end Memo
