import More
import Translation
open Body Terminal
namespace Translation

theorem stable (e : Source) : Stable (lower e) := by
  induction e with
  | interpolate k a b c ia ib ic =>
    exact interpStable _ _ (by simp [ia,ib,ic])
  | one k x ih =>
    exact callStable _ _ _ (Terminal.checked 1 _ (by rfl)) (by simp [ih])
  | pair a b ia ib =>
    intro w n
    cases n with
    | zero => intro s v t bad; cases bad
    | succ n =>
      rw [preservation, execute, ← preservation w n a, ← preservation w n b]
      apply Terminal.bind
      · apply cleanFor
        intro x h acc
        simp only [List.mem_cons,List.not_mem_nil,or_false] at h
        rcases h with rfl | rfl
        · exact Terminal.bind (ia w n) fun _ => pureClean _
        · exact Terminal.bind (ib w n) fun _ => pureClean _
      · intro z; exact pureClean _
  | group x ih =>
    intro w n
    cases n with
    | zero => intro s v t bad; cases bad
    | succ n => exact ih w n
  | short stop l r il ir =>
    intro w n
    cases n with
    | zero => intro s v t bad; cases bad
    | succ n =>
      rw [preservation, execute, ← preservation w n l, ← preservation w n r]
      apply Terminal.bind (il w n)
      intro x
      split
      · exact pureClean _
      · exact ir w n
  | assign f k x ih =>
    intro w n
    cases n with
    | zero => intro s v t bad; cases bad
    | succ n =>
      rw [preservation, execute, ← preservation w n x]
      apply Terminal.bind (ih w n)
      intro x
      cases f <;> intro s v t bad <;> cases bad
  | choose test a b it ia ib =>
    intro w n
    cases n with
    | zero => intro s v t bad; cases bad
    | succ n =>
      rw [preservation, execute, ← preservation w n test, ← preservation w n a, ← preservation w n b]
      apply Terminal.bind (it w n)
      intro x
      split
      · exact ia w n
      · exact ib w n
  | message safe k r ih =>
    intro w n
    cases n with
    | zero => intro s v t bad; cases bad
    | succ n =>
      rw [preservation, execute, ← preservation w n r]
      apply Terminal.bind (ih w n)
      intro x
      cases safe <;> cases x <;> first | exact invokeClean w k _ [] | exact pureClean _
  | truth b => cases b <;> exact Terminal.checked 1 _ (by rfl)
  | _ => exact Terminal.checked 1 _ (by rfl)

#print axioms stable
end Translation

namespace Translation
theorem steps (w : World) (n : Nat) (a b : Source) :
    eval w (n+1) (lower (.pair a b)) =
      (eval w n (lower a) >>= fun _ => eval w n (lower b)) := by
  rw [preservation,execute,← preservation w n a,← preservation w n b]
  simp

theorem tailNormal {a b : Source} {ir : Expr} {w n s v t}
    (cert : full (.pair a b) ir = true)
    (h : Allows w (n+1) ir s (.normal v) t) :
    ∃ u, Allows w n (lower b) u (.normal v) t := by
  have eq := h.1
  unfold run at eq
  rw [(exactTree ir _).mp cert, steps, Terminal.step] at eq
  cases e : (eval w n (lower a)).run s with
  | mk ans u =>
    rw [e] at eq
    cases ans with
    | ok x => exact ⟨u,eq,by simp⟩
    | error ex =>
      cases ex with
      | ret y => exact False.elim (stable a w n s y u e)
      | _ => cases eq
#print axioms tailNormal
end Translation
