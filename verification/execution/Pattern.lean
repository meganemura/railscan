import Body
open Body
namespace Pattern

theorem compile (w : World) (n : Nat) (k : String) (pattern : Expr) :
    eval w (n+1) (.node "dispatch" k [pattern]) =
      (eval w n pattern >>= fun v => invoke w k w.self [v]) := by
  change (do
    let vs ← [pattern].mapM (eval w n)
    invoke w k w.self vs) = _
  simp

theorem absent (w : World) (n : Nat) (k : String) (pattern : Expr) (s t : State) (v : V)
    (value : (eval w n pattern).run s = (.ok v,t))
    (missing : w.send k w.self [v] t.heap = none) :
    (eval w (n+1) (.node "dispatch" k [pattern])).run s = (.error .unknown,t) := by
  rw [compile]
  change (ExceptT.bindCont (fun x : V => invoke w k w.self [x])
    ((eval w n pattern).run s).1).run ((eval w n pattern).run s).2 = _
  rw [value]
  exact Body.missing w k t w.self [v] missing
#print axioms absent
end Pattern
