import Cleanup
import Layers
open Body Layers
namespace CleanupReturn

def wrap (c : Claim) (k : String) (z : Expr) : Claim :=
  { c with expr := .node "ensure" k [c.expr,z] }

-- Cleanup may raise. An explicit return from cleanup needs a separate proof,
-- even when the original body raised or was about to escape a block.
theorem sound (body : Sound c)
    (frame : ∀ w s n o t a u v, c.entry w s →
      (eval w n c.expr).run s = (o,t) →
      (eval w n z).run t = (.ok a,u) →
      c.result w s v t → c.result w s v u)
    (override : ∀ w s n o t v u, c.entry w s →
      (eval w n c.expr).run s = (o,t) →
      (eval w n z).run t = (.error (.ret v),u) → c.result w s v u) :
    Sound (wrap c k z) := by
  intro w s fuel v post pre ok
  have h := ok.1
  change run w fuel (.node "ensure" k [c.expr,z]) s = _ at h
  cases fuel with
  | zero => cases h
  | succ n =>
    unfold run at h
    rw [Cleanup.model] at h
    generalize work : (eval w n c.expr).run s = p
    obtain ⟨o,t⟩ := p
    by_cases miss : o = .error .unknown
    · subst o
      rw [Cleanup.unavailable work] at h
      cases h
    rw [Cleanup.effect work miss] at h
    cases cl : (eval w n z).run t with
    | mk r u =>
      rw [cl] at h
      cases r with
      | ok a =>
        have result := fun y (hy : Allows w n c.expr s (.normal y) t) => frame w s n o t a u y pre work cl (body w s n y t pre hy)
        cases o with
        | ok x =>
          cases h
          apply result
          exact ⟨by unfold run; rw [work],by simp⟩
        | error e =>
          cases e <;> cases h
          apply result
          exact ⟨by unfold run; rw [work],by simp⟩
      | error e =>
        cases e <;> cases h
        exact override w s n o t _ _ pre work cl

theorem stable (body : Sound c) (noRet : Terminal.Stable z)
    (persistent : ∀ w s v t u, c.result w s v t → c.result w s v u) :
    Sound (wrap c k z) :=
  sound body (fun w s _ _ t _ u v _ _ _ => persistent w s v t u)
    (fun w _ n _ t v u _ _ h => False.elim (noRet w n t v u h))

def valueOnly (e : Expr) (P : V → Prop) (entry : World → State → Prop) : Claim :=
  ⟨e,entry,fun _ _ v _ => P v⟩

theorem rows (body : Sound (valueOnly e (fun v => ∃ xs, v = .array xs) entry))
    (noRet : Terminal.Stable z) :
    Sound (wrap (valueOnly e (fun v => ∃ xs, v = .array xs) entry) k z) :=
  stable body noRet (fun _ _ _ _ _ h => h)

theorem replaced (w : World) (s : State) :
    Allows w 3 (.node "ensure" "" [.node "array" "" [],
      .node "return" "" [.node "false" "" []]]) s (.normal (.bool false)) s :=
  ⟨rfl,by simp⟩

theorem mutated (w : World) (s : State) :
    Allows w 3 (.node "ensure" "" [.node "array" "" [],
      .node "put" "closed" [.node "true" "" []]]) s (.normal (.array []))
      {s with heap := write s.heap "closed" (.bool true)} :=
  ⟨rfl,by simp⟩
#print axioms sound
#print axioms rows
#print axioms replaced
#print axioms mutated

def arrayBody (localName collect freeze : String) :=
  Expr.node "call" freeze [.node "call" collect [.node "get" localName []]]

def closeUnless (stmt test close : String) :=
  Expr.node "if" "" [.node "call" test [.node "get" stmt []],.node "nil" "" [],
    .node "call" close [.node "get" stmt []]]

def collectEntry (P : V → Prop) (name collect freeze : String) (w : World) (s : State) :=
  (∀ v h, w.send collect (read s.locals name) [] s.heap = some (.ok v,h) →
    ∃ xs, v = .array xs ∧ ∀ x ∈ xs, P x) ∧
  (∀ xs h v u, w.send freeze (.array xs) [] h = some (.ok v,u) → v = .array xs)


theorem invRun (s : State) : (invoke w k r args).run s =
    (finish (w.send k r args s.heap)).run s := rfl
theorem hit (s : State) : (finish (some (.ok x,h))).run s = (.ok x,{s with heap := h}) := rfl

theorem collectSound : Sound (valueOnly (arrayBody name collect freeze)
    (fun v => ∃ xs, v = .array xs ∧ ∀ x ∈ xs, P x) (collectEntry P name collect freeze)) := by
  intro w s n v post entry ok
  change collectEntry P name collect freeze w s at entry
  change ∃ xs, v = .array xs ∧ ∀ x ∈ xs, P x
  have h := ok.1
  change run w n (arrayBody name collect freeze) s = _ at h
  match n with
  | 0 | 1 | 2 => cases h
  | n+3 =>
    unfold run at h
    have eq : (eval w (n+3) (arrayBody name collect freeze)).run s =
        (finish (w.send collect (read s.locals name) [] s.heap) >>= fun r => invoke w freeze r []).run s := by
      rfl
    rw [eq,Terminal.step] at h
    cases e : w.send collect (read s.locals name) [] s.heap with
    | none => rw [e] at h; cases h
    | some a =>
      obtain ⟨o,t⟩ := a
      rw [e] at h
      cases o with
      | error => cases h
      | ok x =>
        obtain ⟨xs,rfl,types⟩ := entry.1 _ _ e
        simp only [hit,invRun] at h
        cases j : w.send freeze (.array xs) [] t with
        | none => rw [j] at h; cases h
        | some b =>
          obtain ⟨p,u⟩ := b
          rw [j] at h
          cases p with
          | error => cases h
          | ok result =>
            cases h
            exact ⟨xs,entry.2 _ _ _ _ j,types⟩

theorem fragment : Sound (wrap (valueOnly (arrayBody name collect freeze)
    (fun v => ∃ xs, v = .array xs ∧ ∀ x ∈ xs, P x) (collectEntry P name collect freeze)) k
    (closeUnless stmt test close)) :=
  stable collectSound (Terminal.extendedSound 8 _ (by rfl)) (fun _ _ _ _ _ h => h)
#print axioms fragment
end CleanupReturn
