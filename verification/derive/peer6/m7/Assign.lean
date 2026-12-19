import Terminal
open Body Terminal
namespace Assign

def body (getter writer arg : String) : Expr :=
  .node "seq" "" [.node "setter" writer [
    .node "call" getter [.node "self" "" []], .node "get" arg []]]

theorem preserves {w : World} {s post : State} {v : V} {g k a : String}
    {n : Nat} {P : V → Prop} (input : P (read s.locals a))
    (normal : run w n (body g k a) s = (.normal v, post)) :
    v = read s.locals a ∧ P v ∧ post.locals = s.locals := by
  match n with
  | 0 | 1 | 2 | 3 =>
    change (Outcome.unknown,s) = (Outcome.normal v,post) at normal
    cases normal
  | m+4 =>
    change outcome ((do
      let r ← eval w (m+2) (.node "call" g [.node "self" "" []])
      let args ← [Expr.node "get" a []].mapM (eval w (m+2))
      if "setter".endsWith "setter" then
        let _ ← invoke w k r args
        let some x := args.getLast? | throw Exit.unknown
        return x
      invoke w k r args : M V).run s) = _ at normal
    rw [step] at normal
    have gt : (eval w (m+2) (.node "call" g [.node "self" "" []])).run s = (finish (w.send g w.self [] s.heap)).run s := rfl
    rw [gt] at normal
    cases h : w.send g w.self [] s.heap with
    | none => rw [h] at normal; cases normal
    | some p =>
      rw [h] at normal
      obtain ⟨out,heap⟩ := p
      cases out with
      | error => cases normal
      | ok r =>
        have suffix : "setter".endsWith "setter" = true := by
          apply String.Slice.endsWith_string_iff.mpr
          simp
        simp only [suffix, ite_true] at normal
        change outcome ((do
          let _ ← finish (w.send k r [read s.locals a] heap)
          pure (read s.locals a) : M V).run {s with heap := heap}) = _ at normal
        cases h2 : w.send k r [read s.locals a] heap with
        | none => rw [h2] at normal; cases normal
        | some q =>
          rw [h2] at normal
          obtain ⟨ans,last⟩ := q
          cases ans with
          | error => cases normal
          | ok =>
            change (Outcome.normal (read s.locals a),{s with heap := last}) = (Outcome.normal v,post) at normal
            cases normal
            exact ⟨rfl,input,rfl⟩
#print axioms preserves
end Assign
