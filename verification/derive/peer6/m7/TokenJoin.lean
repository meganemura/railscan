import CommitCore
open Body Commit ScopeCalls
namespace TokenJoin
variable {A R : V → Prop} {w : World}

-- Right arm raises or does not complete. No assumption on its heap effects.
theorem fallback
    (left : ∀ n s x u, (eval w n l).run s = (.ok x,u) → Tuple A R x ∨ x = .null)
    (right : ∀ n s x u, (eval w n r).run s ≠ (.ok x,u))
    (ok : (eval w fuel (.node "or" "" [l,r])).run s = (.ok v,t)) :
    Tuple A R v := by
  cases fuel with
  | zero => cases ok
  | succ n =>
    rw [eval] at ok
    obtain ⟨x,u,h,last⟩ := splitOk ok
    rcases left n s x u h with pair|rfl
    · obtain ⟨a,b,rfl,aa,bb⟩ := pair
      change (pure (V.array [a,b]) : M V).run u = _ at last
      cases last
      exact ⟨a,b,rfl,aa,bb⟩
    · exact False.elim (right n u v t last)

-- Only exact two-element arrays or nil, no arbitrary to_ary.
inductive Unpack : V → V → V → Prop
  | pair (a b) : Unpack (.array [a,b]) a b
  | empty : Unpack .null .null .null

inductive Edge (A R : V → Prop) : V → V → Prop
  | code : Tuple A R v → Unpack v a b → Edge A R a b
  | device : (Tuple A R v ∨ v = .null) → Unpack v a b → Edge A R a b
  | rotate : A a → R b → Edge A R a b

theorem correlated (edge : Edge A R a b) :
    (A a ∧ R b) ∨ (a = .null ∧ b = .null) := by
  cases edge with
  | rotate h g => exact .inl ⟨h,g⟩
  | code h u =>
    obtain ⟨_,_,rfl,h,g⟩ := h
    cases u
    exact .inl ⟨h,g⟩
  | device h u =>
    rcases h with ⟨_,_,rfl,h,g⟩|rfl
    · cases u; exact .inl ⟨h,g⟩
    · cases u; exact .inr ⟨rfl,rfl⟩

theorem normal (edge : Edge A R a b)
    (first : w.send k a [] heap = some (.ok x,post))
    (nilFails : ∀ h z t, w.send k .null [] h ≠ some (.ok z,t)) : A a ∧ R b := by
  rcases correlated edge with both|⟨rfl,_⟩
  · exact both
  · exact False.elim (nilFails _ _ _ first)

#print axioms fallback
#print axioms normal
end TokenJoin

namespace TokenJoin
variable {A R : V → Prop} {w : World}

theorem guarded
    (factory : ∀ n s r t, (eval w n rhs).run s = (.ok r,t) → R r)
    (frame : ∀ n s x t, R (Body.read s.locals var) →
      (eval w n update).run s = (.ok x,t) → R (Body.read t.locals var))
    (issue : ∀ r h a t, R r → w.send k r [] h = some (.ok a,t) → A a)
    (run : (eval w fuel (.node "if" "" [testExpr,
      .node "seq" "" [.node "let" var [rhs],update,pair k var],.node "nil" "" []])).run s =
      (.ok v,t)) : Tuple A R v ∨ v = .null := by
  match fuel with
  | 0 => cases run
  | n+1 =>
    rw [eval] at run
    obtain ⟨x,u,_,last⟩ := splitOk run
    split at last
    · match n with
      | 0 | 1 => cases last
      | d+2 =>
        erw [Prefix.evalSeq w (d+1) [.node "let" var [rhs],update] (pair k var),
          Prefix.chain] at last
        obtain ⟨a,i,assigned,rest⟩ := splitOk last
        rw [Prefix.chain] at rest
        obtain ⟨b,j,updated,done⟩ := splitOk rest
        rw [eval] at assigned
        obtain ⟨r,h,rhsRun,writeRun⟩ := splitOk assigned
        cases writeRun
        have bound := factory _ _ _ _ rhsRun
        exact .inl (tuple (frame _ _ _ _ (by simpa [Body.read,write] using bound) updated)
          issue (n:=d+1) done)
    · cases n <;> cases last
      exact .inr rfl
#print axioms guarded
end TokenJoin

namespace TokenJoin

-- Ordered flat hash in Body. Field contracts are checked at each reached state.
inductive Fields (w : World) (n : Nat) : State → List Expr → List (V → Prop) → Prop
  | nil : Fields w n s [] []
  | cons : (∀ x t, (eval w n e).run s = (.ok x,t) → P x) →
      (∀ x t, (eval w n e).run s = (.ok x,t) → Fields w n t es ps) →
      Fields w n s (e::es) (P::ps)

inductive Matches : List (V → Prop) → List V → Prop
  | nil : Matches [] []
  | cons {P : V → Prop} : P x → Matches ps xs → Matches (P::ps) (x::xs)

theorem entries (fields : Fields w n s es ps)
    (ok : (es.mapM (eval w n)).run s = (.ok vs,t)) :
    Matches ps vs := by
  induction es generalizing ps s vs with
  | nil =>
    cases fields
    rw [List.mapM_nil] at ok
    cases ok
    exact .nil
  | cons e es ih =>
    cases fields with
    | cons contract restFields =>
      rw [List.mapM_cons] at ok
      obtain ⟨x,u,h,rest⟩ := splitOk ok
      obtain ⟨xs,b,tail,last⟩ := splitOk rest
      cases last
      exact .cons (contract _ _ h) (ih (restFields _ _ h) tail)

theorem record (fields : Fields w n s es ps)
    (ok : (eval w (n+1) (.node "hash" "" es)).run s = (.ok v,t)) :
    ∃ vs, v = .hash false vs ∧ Matches ps vs := by
  rw [eval] at ok
  obtain ⟨vs,u,h,last⟩ := splitOk ok
  cases last
  exact ⟨vs,rfl,entries fields h⟩
#print axioms record
end TokenJoin
