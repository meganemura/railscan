import CountLocal
open Body LastEach
namespace CountTail

def MayFail (go : Expr → M V) (name key : String) (b : Expr) (x : V) :=
  ∀ a j, Body.read a.locals key = .num j →
    (∃ v t, (yieldOne go name x b).run a = (.ok (.ok v),t) ∧
      Body.read t.locals key = .num (j+1)) ∨
    (∃ ex t, (yieldOne go name x b).run a = (.ok (.error (.raised ex)),t) ∧
      Body.read t.locals key = .num j) ∨
    (∃ t, (yieldOne go name x b).run a = (.error .unknown,t))

theorem partialSteps (go : Expr → M V) (name key : String) (b : Expr)
    (xs : List V) (s : State) (i : Int) (init : Body.read s.locals key = .num i)
    (tick : ∀ x ∈ xs, MayFail go name key b x) :
    (∃ t, (loop go name b xs).run s = (.ok (none,[]),t) ∧
      Body.read t.locals key = .num (i+xs.length)) ∨
    (∃ ex t, ∃ (k : Nat), k < xs.length ∧ (loop go name b xs).run s = (.error (.raised ex),t) ∧
      Body.read t.locals key = .num (i+k)) ∨
    (∃ t, (loop go name b xs).run s = (.error .unknown,t)) := by
  induction xs generalizing s i with
  | nil => exact .inl ⟨s,rfl,by simpa using init⟩
  | cons x xs ih =>
    rcases tick x (by simp) s i init with ⟨v,u,hu,inc⟩ | ⟨ex,t,h,keep⟩ | ⟨t,h⟩
    · have next : (loop go name b (x::xs)).run s = (loop go name b xs).run u := by
        simp [loop]
        rw [step,hu]
        rfl
      rw [next]
      rcases ih u (i+1) inc (fun y hy => tick y (List.mem_cons_of_mem _ hy)) with
        ⟨t,h,done⟩ | ⟨ex,t,k,lt,h,done⟩ | miss
      · exact .inl ⟨t,h,by rw [done]; congr 1; simp; omega⟩
      · exact .inr (.inl ⟨ex,t,k+1,by simpa,h,by rw [done]; congr 1; omega⟩)
      · exact .inr (.inr miss)
    · refine .inr (.inl ⟨ex,t,0,by simp,?_,by simpa using keep⟩)
      simp [loop]
      rw [step,h]
      rfl
    · refine .inr (.inr ⟨t,?_⟩)
      simp [loop]
      rw [step,h]

theorem partialCount (w : World) (n : Nat) (key e name : String) (src b : Expr)
    (s u : State) (xs : List V)
    (selected : (eval w (n+3) src).run (start s key) = (.ok (.array xs),u))
    (zero : Body.read u.locals key = .num 0)
    (permitted : w.permits e (.array xs) = true)
    (tick : ∀ x ∈ xs, MayFail (eval w (n+3)) name key b x) :
    let result := run w (n+5) (localTree key e name src b) s
    (result.1 = .normal (.num xs.length) ∧ Body.read result.2.locals key = .num xs.length) ∨
    (∃ ex, ∃ k : Nat, k < xs.length ∧ result.1 = .raised ex ∧
        Body.read result.2.locals key = .num k) ∨
    result.1 = .unknown := by
  have split := TailExit.splitSeq w (n+4) [.node "let" key [.node "int" "0" []],eachExpr e name src b] (.node "get" key [])
  have pair := TailExit.snoc (eval w (n+4)) [.node "let" key [.node "int" "0" []]] (eachExpr e name src b)
  simp only [List.cons_append,List.nil_append] at split pair
  have mid : (TailExit.sequence (eval w (n+4)) [.node "let" key [.node "int" "0" []],eachExpr e name src b]).run s =
      (block (eval w (n+3)) w "each" e (.array xs) name b).run u := by
    rw [pair,step]
    change (eval w (n+3) src >>= fun r => block (eval w (n+3)) w "each" e r name b).run (start s key) = _
    rw [step,selected]
  unfold run localTree
  rw [split,step,mid,← walk,expose _ _ _ _ _ _ permitted,step]
  rcases partialSteps _ _ _ _ xs u 0 zero tick with ⟨t,h,done⟩ | ⟨ex,t,k,lt,h,done⟩ | ⟨t,h⟩
  · rw [h]
    simp only [Int.zero_add] at done
    left
    change Outcome.normal (Body.read t.locals key) = _ ∧ Body.read t.locals key = _
    rw [done]
    exact ⟨rfl,rfl⟩
  · rw [h]
    exact .inr (.inl ⟨ex,k,lt,rfl,by simpa using done⟩)
  · rw [h]
    exact .inr (.inr rfl)
#print axioms partialCount
end CountTail
