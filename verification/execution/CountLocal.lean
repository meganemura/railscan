import LastEach
import TailExit
open Body LastEach
namespace CountTail

def eachExpr (e name : String) (src b : Expr) : Expr :=
  .node "each" e [src,.node "bind" name [],b]

def localTree (key e name : String) (src b : Expr) : Expr :=
  .node "seq" "" [.node "let" key [.node "int" "0" []],
    eachExpr e name src b, .node "get" key []]

-- A successful callback may change the heap and unrelated locals.
theorem steps (go : Expr → M V) (name key : String) (b : Expr)
    (xs : List V) (s : State) (i : Int) (init : Body.read s.locals key = .num i)
    (tick : ∀ x ∈ xs, ∀ u j, Body.read u.locals key = .num j →
      ∃ v t, (yieldOne go name x b).run u = (.ok (.ok v),t) ∧
        Body.read t.locals key = .num (j+1)) :
    ∃ t, (loop go name b xs).run s = (.ok (none,[]),t) ∧
      Body.read t.locals key = .num (i+xs.length) := by
  induction xs generalizing s i with
  | nil => exact ⟨s,rfl,by simpa using init⟩
  | cons x xs ih =>
    obtain ⟨v,u,hu,inc⟩ := tick x (by simp) s i init
    obtain ⟨t,ht,done⟩ := ih u (i+1) inc (fun y hy => tick y (List.mem_cons_of_mem _ hy))
    refine ⟨t,?_,?_⟩
    · simp [loop]
      rw [step,hu]
      exact ht
    · rw [done]
      congr 1
      simp
      omega

def start (s : State) (key : String) : State :=
  {s with locals := write s.locals key (.num 0)}

theorem localCount (w : World) (n : Nat) (key e name : String) (src b : Expr)
    (s u : State) (xs : List V)
    (selected : (eval w (n+3) src).run (start s key) = (.ok (.array xs),u))
    (zero : Body.read u.locals key = .num 0)
    (permitted : w.permits e (.array xs) = true)
    (tick : ∀ x ∈ xs, ∀ a j, Body.read a.locals key = .num j →
      ∃ v t, (yieldOne (eval w (n+3)) name x b).run a = (.ok (.ok v),t) ∧
        Body.read t.locals key = .num (j+1)) :
    ∃ t, Allows w (n+5) (localTree key e name src b) s (.normal (.num xs.length)) t ∧
      Body.read t.locals key = .num xs.length := by
  obtain ⟨t,ht,final⟩ := steps _ _ _ _ xs u 0 zero tick
  simp only [Int.zero_add] at final
  have iter : (eval w (n+4) (eachExpr e name src b)).run (start s key) =
      (.ok (.array xs),t) := by
    change (eval w (n+3) src >>= fun r => block (eval w (n+3)) w "each" e r name b).run _ = _
    rw [step,selected]
    simp only
    rw [← walk,expose _ _ _ _ _ _ permitted,step,ht]
    rfl
  refine ⟨t,⟨?_,by simp⟩,final⟩
  have split := TailExit.splitSeq w (n+4) [.node "let" key [.node "int" "0" []],eachExpr e name src b] (.node "get" key [])
  have pair := TailExit.snoc (eval w (n+4)) [.node "let" key [.node "int" "0" []]] (eachExpr e name src b)
  simp only [List.cons_append,List.nil_append] at split pair
  have mid : (TailExit.sequence (eval w (n+4)) [.node "let" key [.node "int" "0" []],eachExpr e name src b]).run s = (.ok (.array xs),t) := by
    rw [pair,step]
    exact iter
  unfold run localTree
  rw [split,step,mid]
  change (Outcome.normal (Body.read t.locals key),t) = _
  rw [final]
#print axioms localCount
end CountTail
