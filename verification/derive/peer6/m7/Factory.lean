import ScopeCore
open Body Terminal Correlated
namespace Factory

theorem bindStep {α β : Type} (m : M α) (k : α → M β) (s : State) :
    (m >>= k).run s =
      match m.run s with
      | (.ok x,t) => (k x).run t
      | (.error e,t) => (.error e,t) := by
  change (ExceptT.bindCont k (m.run s).1).run (m.run s).2 = _
  cases (m.run s) with
  | mk a t => cases a <;> rfl
def make (site code arg msg : String) :=
  Expr.node "seq" "" [.node "call" site [.node "self" "" [],.node "sym" code [],
    .node "or" "" [.node "get" arg [],.node "str" msg []]]]

theorem sent (input : IsText (Body.read s.locals arg) ∨ Body.read s.locals arg = .null)
    (ok : Allows w fuel (make site code arg msg) s (.normal v) t) :
    ∃ text, (invoke w site w.self [.sym code,.str text]).run s = (.ok v,t) := by
  have h := ok.1
  match fuel with
  | 0 | 1 | 2 | 3 => cases h
  | n+4 =>
    let x := Body.read s.locals arg
    have eq : Body.run w (n+4) (make site code arg msg) s =
        outcome ((invoke w site w.self [.sym code,if truthy x then x else .str msg]).run s) := by
      change outcome ((([Expr.node "sym" code [],.node "or" "" [.node "get" arg [],.node "str" msg []]].mapM (eval w (n+2))) >>= invoke w site w.self).run s) = _
      rw [List.mapM_cons,List.mapM_cons,List.mapM_nil]
      have hd : (eval w (n+2) (.node "or" "" [.node "get" arg [],.node "str" msg []])).run s = (.ok (if truthy x then x else .str msg),s) := by
        change ((if truthy x == true then pure x else pure (.str msg) : M V).run s) = _
        cases truthy x <;> rfl
      have sym : (eval w (n+2) (.node "sym" code [])).run s = (.ok (.sym code),s) := rfl
      simp only [bindStep,sym,hd]
      rfl
    rw [eq] at h
    have str : IsText (if truthy x then x else .str msg) := by
      rcases input with ⟨a,hx⟩|hx
      · change x = _ at hx
        rw [hx]
        exact ⟨a,rfl⟩
      · change x = _ at hx
        rw [hx]
        exact ⟨msg,rfl⟩
    obtain ⟨z,hz⟩ := str
    rw [hz] at h
    refine ⟨z,?_⟩
    change outcome ((finish (w.send site w.self [.sym code,.str z] s.heap)).run s) = _ at h
    change (finish (w.send site w.self [.sym code,.str z] s.heap)).run s = _
    generalize w.send site w.self [.sym code,.str z] s.heap = r at h ⊢
    match r with
    | none | some (.error _,_) => cases h
    | some (.ok _,_) => cases h; rfl
#print axioms sent
end Factory
