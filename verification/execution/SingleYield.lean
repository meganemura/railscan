import More
open Body
namespace SingleYield

def outer (name key arg : String) (body : Expr) : Expr :=
  .node "sendBlock" key [.node "self" "" [],.node "bind" name [],body,.node "get" arg []]

theorem complete (w : World) (n : Nat) (name key arg : String) (body : Expr)
    (s t : State) (statement answer : V)
    (allow : w.permits key w.self = true)
    (enter : (invoke w ("yield:" ++ key) w.self [read s.locals arg]).run s =
        (.ok (.array [statement]),s))
    (callback : (yieldOne (eval w (n+1)) name statement body).run s = (.ok (.ok answer),t)) :
    (eval w (n+2) (outer name key arg body)).run s =
      (invoke w ("done:" ++ key) w.self [read s.locals arg,.array [answer]]).run t := by
  have a : eval w (n+1) (.node "self" "" []) = pure w.self := rfl
  have b : eval w (n+1) (.node "get" arg []) =
      (do return read (← get).locals arg) := rfl
  unfold outer
  rw [eval]
  simp [a,b,allow]
  have readState (u : State) : (get : M State).run u = (.ok u,u) := rfl
  rw [Terminal.step, readState]
  simp only
  rw [Terminal.step, enter]
  simp
  have yes (m : Body.Map) : m.filter (fun _ => true) = m := by induction m <;> simp_all only [List.filter_cons, List.filter_nil, ite_true]
  have no (m : Body.Map) : m.filter (fun _ => false) = [] := by induction m <;> simp_all only [List.filter_cons, List.filter_nil, Bool.false_eq_true, ite_false]
  simp only [yes,no,List.nil_append]
  have ident (u : State) : (modify (fun x : State => x) : M Unit).run u = (.ok (),u) := rfl
  rw [Terminal.step, readState]
  simp only
  rw [Terminal.step, ident]
  simp only
  rw [Terminal.step, callback]
  simp
  rfl
#print axioms complete

theorem normal (w : World) (n : Nat) (name key arg : String) (body : Expr)
    (s t u : State) (statement answer : V)
    (allow : w.permits key w.self = true)
    (enter : (invoke w ("yield:" ++ key) w.self [read s.locals arg]).run s =
        (.ok (.array [statement]),s))
    (callback : (yieldOne (eval w (n+1)) name statement body).run s = (.ok (.ok answer),t))
    (finish : (invoke w ("done:" ++ key) w.self [read s.locals arg,.array [answer]]).run t =
        (.ok answer,u)) :
    Allows w (n+3) (.node "seq" "" [outer name key arg body]) s (.normal answer) u := by
  refine ⟨?_, by simp⟩
  have seq : eval w (n+3) (.node "seq" "" [outer name key arg body]) =
      eval w (n+2) (outer name key arg body) := rfl
  unfold run
  rw [seq,complete w n name key arg body s t statement answer allow enter callback,finish]
#print axioms normal
end SingleYield
