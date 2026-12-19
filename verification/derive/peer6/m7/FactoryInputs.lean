import Terminal
open Body Terminal
namespace FactoryInputs

theorem bindStep {α β : Type} (m : M α) (k : α → M β) (s : State) :
    (m >>= k).run s =
      match m.run s with
      | (.ok x,t) => (k x).run t
      | (.error e,t) => (.error e,t) := by
  change (ExceptT.bindCont k (m.run s).1).run (m.run s).2 = _
  cases (m.run s) with
  | mk a t => cases a <;> rfl
def arguments (code arg msg : String) :=
  [Expr.node "sym" code [],.node "or" "" [.node "get" arg [],.node "str" msg []]]

-- Quantify over entry into dispatch. No assumption that new returns normally.
theorem actual {w : World} {s : State}
    (input : (∃ a, Body.read s.locals arg = .str a) ∨ Body.read s.locals arg = .null)
    (reached : (inputs w fuel (.node "self" "" []) (arguments code arg msg)).run s =
      (.ok (recv,argv),u)) :
    recv = w.self ∧ u = s ∧ ∃ text, argv = [.sym code,.str text] := by
  match fuel with
  | 0 => cases reached
  | 1 =>
    have exhausted : (inputs w 1 (.node "self" "" []) (arguments code arg msg)).run s = (.error .unknown,s) := rfl
    rw [exhausted] at reached
    cases reached
  | n+2 =>
    let x := Body.read s.locals arg
    have hd : (eval w (n+2) (.node "or" "" [.node "get" arg [],.node "str" msg []])).run s =
        (.ok (if truthy x then x else .str msg),s) := by
      change ((if truthy x == true then pure x else pure (.str msg) : M V).run s) = _
      cases truthy x <;> rfl
    have sym : (eval w (n+2) (.node "sym" code [])).run s = (.ok (.sym code),s) := rfl
    have self : (eval w (n+2) (.node "self" "" [])).run s = (.ok w.self,s) := rfl
    have eq : (inputs w (n+2) (.node "self" "" []) (arguments code arg msg)).run s =
        (.ok (w.self,[.sym code,if truthy x then x else .str msg]),s) := by
      simp only [inputs,arguments,List.mapM_cons,List.mapM_nil,bindStep,self,sym,hd]
      rfl
    rw [eq] at reached
    cases reached
    refine ⟨rfl,rfl,?_⟩
    rcases input with ⟨a,h⟩|h
    · change x = _ at h
      rw [h]
      exact ⟨a,rfl⟩
    · change x = _ at h
      rw [h]
      exact ⟨msg,rfl⟩
#print axioms actual
end FactoryInputs
