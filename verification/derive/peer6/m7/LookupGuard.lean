import ReadCore
open Body Terminal Correlated ScopeCalls ReRead
namespace LookupGuard
def localAt (var : String) (s : State) := Body.read s.locals var

theorem preserves (w var k) : Preserves w (localAt var) k := by
  intro r args s v t h
  unfold localAt
  rw [Correlated.send _ _ _ _ _ _ _ h]

def cond (var k cls : String) (extra : Expr) :=
  Expr.node "and" "" [ReRead.guard (.node "get" var []) k cls,extra]

theorem refined (test : Test w k) (safeExtra : safe 32 extra = true)
    (ok : (eval w n (cond var k cls extra)).run s = (.ok v,t))
    (yes : truthy v = true) : IsText (localAt var t) := by
  cases n with
  | zero => cases ok
  | succ n =>
    unfold cond at ok
    rw [eval] at ok
    obtain ⟨x,u,h,last⟩ := splitOk ok
    have first : ReadAt w (localAt var) (.node "get" var []) := by
      intro d b y z run
      cases d <;> cases run
      exact ⟨rfl,rfl⟩
    cases hx : truthy x with
    | false =>
      simp only [hx] at last
      cases last
      simp [hx] at yes
    | true =>
      have text := tested first (preserves w var cls) (preserves w var k) test h hx
      simp only [hx] at last
      have eq := frame 32 extra safeExtra n u v t last
      unfold localAt
      rw [eq]
      exact text

theorem lookup {P : V → Prop} (test : Test w k) (safeExtra : safe 32 extra = true)
    (body : ∀ d mid z post, IsText (localAt var mid) →
      Allows w d query mid (.normal z) post → P z ∨ z = .null)
    (run : Allows w fuel (Choice.branch (cond var k cls extra) query (.node "nil" "" []))
      s (.normal v) t) : P v ∨ v = .null := by
  have clean : Stable (cond var k cls extra) := by
    apply Correlated.stable 33
    change (true && safe 32 extra) = true
    simp [safeExtra]
  obtain ⟨d,u,b,h,selected⟩ := Choice.selected clean run
  split at selected
  · exact body _ _ _ _ (refined test safeExtra h (by assumption)) selected
  · have done := selected.1
    cases d with
    | zero => cases done
    | succ =>
      change (Outcome.normal .null,u) = (Outcome.normal v,t) at done
      cases done
      exact .inr rfl

def candidate : Expr → Bool
  | .node "seq" "" [.node "if" "" [.node "and" "" [
      .node "call" k [.node "get" _ [],.node "constant" cls []],extra],
      .node "seq" "" [.node "call" q _],.node "nil" "" []]] =>
    (k.splitOn ":")[3]? == some "is_a?" && (cls.splitOn ":")[3]? == some "String" &&
    (q.splitOn ":")[3]? == some "find_by" && safe 32 extra
  | _ => false
#print axioms lookup
end LookupGuard

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Choice.Entry))
  IO.println (Lean.toJson ((rows.filter fun r => LookupGuard.candidate r.expr).map (·.line))).compress

namespace Metadata
-- Separate from Body. Successful branches only, including rescued exceptions.
inductive Refresh (self : V) (byId : V → Prop) : V → Prop
  | cached : Refresh self byId .null
  | updated : Refresh self byId self
  | duplicate : byId v → Refresh self byId v
  | invalid : Refresh self byId .null

inductive Resolution (direct init byId : V → Prop) : V → Prop
  | plain : direct x → Resolution direct init byId x
  | fresh : init x → Resolution direct init byId x
  | stale : init x → Refresh x byId y → Resolution direct init byId y

theorem result {model direct init byId : V → Prop}
    (find : ∀ x, direct x → model x ∨ x = .null)
    (make : ∀ x, init x → model x)
    (unique : ∀ x, byId x → model x)
    (run : Resolution direct init byId v) : model v ∨ v = .null := by
  cases run with
  | plain h => exact find _ h
  | fresh h => exact .inl (make _ h)
  | stale h r =>
    cases r with
    | cached | invalid => exact .inr rfl
    | updated => exact .inl (make _ h)
    | duplicate ok => exact .inl (unique _ ok)
#print axioms result
end Metadata
