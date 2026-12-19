import DefinedField
open Body DefinedField
namespace BoolField

def Ready (w : World) (n : Nat) (rhs : Expr) (s : State) (key : String) :=
  (∃ b, s.heap.lookup key = some (.bool b)) ∨
  (s.heap.lookup key = none ∧ ∃ b t, (eval w n rhs).run s = (.ok (.bool b),t))

theorem result {w : World} {s post : State} {key : String} {rhs : Expr} {n : Nat}
    (pre : Ready w n rhs s key)
    (exit : Allows w (n+4) (cache key rhs) s (.normal v) post) :
    ∃ b, v = .bool b ∧ post.heap.lookup key = some (.bool b) := by
  rcases pre with ⟨b,h⟩ | ⟨h,b,t,e⟩
  · have eq := exit.1.symm.trans (hit w s key _ rhs (n+1) h).1
    cases eq
    exact ⟨b,rfl,h⟩
  · have eq := exit.1.symm.trans (miss w s t key _ rhs n h e).1
    cases eq
    exact ⟨b,rfl,by simp [write]⟩
#print axioms result
end BoolField
