import ExitContract
open Body ExitContract
namespace UnknownElements

def isBool (v : V) := ∃ b, v = .bool b
def isString (v : V) := ∃ s, v = .str s

-- A trace records comparisons that actually ran. No element type restriction.
inductive Contains : List V → V → Prop
  | miss : Contains [] (.bool false)
  | hit : Contains (x::xs) (.bool true)
  | step : Contains xs result → Contains (x::xs) result

theorem boolResult (h : Contains xs v) : isBool v := by
  induction h with
  | miss => exact ⟨_,rfl⟩
  | hit => exact ⟨_,rfl⟩
  | step _ ih => exact ih

-- Ruby short circuiting, including the state after the comparison.
theorem allows {w : World} (early : Early (eval w n lhs) s isBool)
    (membership : ∀ x u, (eval w n lhs).run s = (.ok x,u) → ∃ xs, Contains xs x)
    (path : ∀ u, (eval w n lhs).run s = (.ok (.bool true),u) → Bound w n rhs u isBool) :
    Bound w (n+1) (.node "and" "" [lhs,rhs]) s isBool := by
  intro v t h
  have eq := h.1
  have shape : eval w (n+1) (.node "and" "" [lhs,rhs]) =
      (eval w n lhs >>= fun x => if truthy x == false then pure x else eval w n rhs) := rfl
  unfold run at eq
  rw [shape,Terminal.step] at eq
  cases l : (eval w n lhs).run s with
  | mk a u =>
    rw [l] at eq
    cases a with
    | error e =>
      cases e with
      | ret y => cases eq; exact early _ _ l
      | _ => cases eq
    | ok x =>
      obtain ⟨_,trace⟩ := membership x u l
      obtain ⟨b,rfl⟩ := boolResult trace
      cases b with
      | false => cases eq; exact ⟨_,rfl⟩
      | true => exact path u l v t ⟨eq,by simp⟩

-- Every normally retained interpolation uses a successful string conversion.
inductive Render (convert : V → V → Prop) : List V → List V → Prop
  | empty : Render convert [] []
  | item : convert x (.str s) → Render convert xs ys →
      Render convert (x::xs) (.str ("https://" ++ s)::ys)

theorem strings (h : Render convert xs ys) : ∀ v ∈ ys, isString v := by
  induction h with
  | empty => simp
  | item _ _ ih =>
    intro v mem
    rcases List.mem_cons.mp mem with rfl|tail
    · exact ⟨_,rfl⟩
    · exact ih v tail
#print axioms allows
#print axioms strings
end UnknownElements
