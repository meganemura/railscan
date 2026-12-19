import Cleanup
open Body
namespace ExitStack

abbrev Result := Except Exit V
abbrev Claim := Result → State → Prop

-- Assertions describe known executions. Unknown is never evidence.
def Cert (p : Claim) (body : M V) (initial : State) :=
  ∀ o t, body.run initial = (o,t) → o ≠ .error .unknown → p o t

def Frame (p q : Claim) (cleanup : M V) :=
  ∀ o t, o ≠ .error .unknown → p o t →
    Cert (fun r u => match r with
      | .ok _ => q o u
      | .error e => q (.error e) u) cleanup t

theorem compose {p q : Claim} {x z : M V} (body : Cert p x s)
    (frame : Frame p q z) : Cert q (Cleanup.scope x z) s := by
  intro r u run known
  obtain ⟨a,t,h⟩ : ∃ a t, x.run s = (a,t) := by
    cases x.run s; exact ⟨_,_,rfl⟩
  by_cases miss : a = .error .unknown
  · subst a
    rw [Cleanup.unavailable h] at run
    cases run
    exact False.elim (known rfl)
  rw [Cleanup.effect h miss] at run
  have k := frame a t miss (body _ _ h miss)
  cases hz : z.run t with
  | mk b v =>
    rw [hz] at run
    cases b with
    | ok w =>
      cases run
      exact k _ _ hz (by intro hh; cases hh)
    | error e =>
      cases run
      exact k _ _ hz known

theorem ensureNode {p q : Claim} (body : Cert p (eval w n x) s)
    (frame : Frame p q (eval w n z)) :
    Cert q (eval w (n+1) (.node "ensure" k [x,z])) s := by
  rw [Cleanup.model]
  exact compose body frame

#print axioms ensureNode
end ExitStack

namespace ExitStack
def world : World :=
  ⟨.null,fun _ _ _ _ => none, fun _ _ => true, fun _ => some true, fun _ => none⟩

def stage (op value : String) : Expr :=
  let x := Expr.node "str" value []
  .node "seq" "" [.node "put" "seen" [x], if op == "ok" then x else .node op "" [x]]

def replay (a b c : String) : String :=
  let inner := Expr.node "ensure" "" [stage a "a",stage b "b"]
  let expr := Expr.node "map" "" [.node "array" "" [.node "nil" "" []],
    .node "bind" "i" [], .node "ensure" "" [inner,stage c "c"]]
  let (r,t) := (eval world 20 expr).run {}
  let label := match r with
    | .ok (.array [.str x]) => "map-" ++ x
    | .ok (.str x) => "break-" ++ x
    | .error (.ret (.str x)) => "return-" ++ x
    | .error (.raised (.str x)) => "raise-" ++ x
    | _ => "unknown"
  if read t.heap "seen" == .str "c" then label else "bad-state"
end ExitStack

def main : IO Unit := do
  let ops := ["ok","break","next","return","raise"]
  for a in ops do
    for b in ops do
      for c in ops do
        IO.println (ExitStack.replay a b c)
