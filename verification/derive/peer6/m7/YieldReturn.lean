import CleanupReturn
import SingleYield
import Layers
open Body SingleYield Layers
namespace YieldReturn

def enter (s : State) (name : String) (x : V) :=
  if name.isEmpty then s else {s with locals := write s.locals name x}

theorem origins (cb : (yieldOne go name x b).run s = (.ok (.ok v),t)) :
    ∃ u, (go b).run (enter s name x) = (.ok v,u) ∨
      (go b).run (enter s name x) = (.error (.next v),u) := by
  unfold yieldOne at cb
  have pre (f : State → M (Except Exit V)) :
      (get >>= f).run s = (f s).run s := rfl
  have changeState (f : State → State) (g : Unit → M (Except Exit V)) :
      (modify f >>= g).run s = (g ()).run (f s) := rfl
  have stepY (m : M (Except Exit V)) (k : Except Exit V → M (Except Exit V)) (t : State) :
      (m >>= k).run t = (ExceptT.bindCont k (m.run t).1).run (m.run t).2 := rfl
  rw [pre] at cb
  unfold enter
  cases hn : name.isEmpty <;> simp only [hn, Bool.false_eq_true, ite_false, ite_true, changeState] at *
  all_goals
    rw [stepY,Terminal.captureRun] at cb
    generalize (go b).run _ = p at *
    obtain ⟨r,u⟩ := p
    exact ⟨u,by
      cases r with
      | ok => cases cb; exact Or.inl rfl
      | error e => cases e <;> cases cb; exact Or.inr rfl⟩

#print axioms origins

-- SingleYield.complete fixes the entry and normal callback, but does not
-- require a successful done edge. An exception there gives no normal result.
theorem reverse (allow : w.permits key w.self = true)
    (start : (invoke w ("yield:" ++ key) w.self [read s.locals arg]).run s =
      (.ok (.array [statement]),s))
    (cb : (yieldOne (eval w (n+1)) name statement b).run s = (.ok (.ok answer),t))
    (pass : ∀ v h, w.send ("done:" ++ key) w.self [read s.locals arg,.array [answer]] t.heap =
      some (.ok v,h) → v = answer)
    (ok : Allows w (n+3) (.node "seq" "" [outer name key arg b]) s (.normal v) u) :
    v = answer := by
  have seq : eval w (n+3) (.node "seq" "" [outer name key arg b]) =
      eval w (n+2) (outer name key arg b) := rfl
  have h := ok.1
  unfold run at h
  have reduce (k : String) (xs : List V) :
      (invoke w k w.self xs).run t = (finish (w.send k w.self xs t.heap)).run t := rfl
  rw [seq,complete w n name key arg b s t statement answer allow start cb,reduce] at h
  cases eq : w.send ("done:" ++ key) w.self [read s.locals arg,.array [answer]] t.heap with
  | none => rw [eq] at h; cases h
  | some z =>
    obtain ⟨o,h'⟩ := z
    rw [eq] at h
    cases o with
    | error => cases h
    | ok x => cases h; exact pass _ _ eq

theorem typed {P : V → Prop}
    (inner : Sound ⟨b,pre,fun _ _ x _ => P x⟩)
    (entry : pre w (enter s name statement))
    (next : ∀ y h, (eval w (n+1) b).run (enter s name statement) =
      (.error (.next y),h) → P y)
    (allow : w.permits key w.self = true)
    (start : (invoke w ("yield:" ++ key) w.self [read s.locals arg]).run s =
      (.ok (.array [statement]),s))
    (cb : (yieldOne (eval w (n+1)) name statement b).run s = (.ok (.ok answer),t))
    (pass : ∀ v h, w.send ("done:" ++ key) w.self [read s.locals arg,.array [answer]] t.heap =
      some (.ok v,h) → v = answer)
    (ok : Allows w (n+3) (.node "seq" "" [outer name key arg b]) s (.normal v) u) :
    P v := by
  rw [reverse allow start cb pass ok]
  obtain ⟨h,normal | jump⟩ := origins cb
  · apply inner w _ (n+1) answer h entry
    change Allows w (n+1) b _ _ _
    exact ⟨by unfold run; rw [normal],by simp⟩
  · exact next _ _ jump

#print axioms reverse
#print axioms typed

def Free {α : Type} (m : M α) := ∀ s v post, m.run s ≠ (.error (.next v),post)

theorem bindFree {α β : Type} {m : M α} {k : α → M β}
    (a : Free m) (b : ∀ x, Free (k x)) : Free (m >>= k) := by
  intro s v post h
  change (ExceptT.bindCont k (m.run s).1).run (m.run s).2 = _ at h
  cases eq : m.run s with
  | mk z t =>
    rw [eq] at h
    cases z with
    | ok x => exact b x t v post h
    | error e =>
      change (Except.error e,t) = (Except.error (.next v),post) at h
      cases h
      exact a s v post eq

theorem sendFree (w k r args) : Free (invoke w k r args) := by
  intro s v post h
  rw [CleanupReturn.invRun] at h
  cases eq : w.send k r args s.heap with
  | none => rw [eq] at h; cases h
  | some z =>
    obtain ⟨o,t⟩ := z
    rw [eq] at h
    cases o <;> cases h

theorem unary (hr : ∀ n, Free (eval w n r)) : ∀ n, Free (eval w n (.node "call" k [r])) := by
  intro n
  cases n with
  | zero => intro s v t h; cases h
  | succ n => exact bindFree (hr n) fun x => sendFree w k x []

theorem localFree (w name) : ∀ n, Free (eval w n (.node "get" name [])) := by
  intro n s v t h
  cases n <;> cases h

open CleanupReturn

theorem closeFree (w stmt test close) :
    ∀ n, Free (eval w n (closeUnless stmt test close)) := by
  intro n
  cases n with
  | zero => intro s v t h; cases h
  | succ n =>
    unfold closeUnless
    rw [eval]
    apply bindFree (unary (k:=test) (localFree w stmt) n)
    intro v
    split
    · intro s u t h; cases n <;> cases h
    · exact unary (localFree w stmt) n

theorem scopeFree (x : Free work) (y : Free close) : Free (Cleanup.scope work close) := by
  intro s v post h
  generalize eq : work.run s = p
  obtain ⟨o,t⟩ := p
  by_cases miss : o = .error .unknown
  · subst o
    rw [Cleanup.unavailable eq] at h
    cases h
  rw [Cleanup.effect eq miss] at h
  cases ck : close.run t with
  | mk r u =>
    rw [ck] at h
    cases r with
    | ok a =>
      change (o,u) = _ at h
      cases h
      exact x s v t eq
    | error e =>
      cases h
      exact y t v _ ck

def cleaned (name collect freeze stmt test close : String) :=
  Expr.node "ensure" "" [arrayBody name collect freeze,closeUnless stmt test close]

theorem safeNext (w name collect freeze stmt test close) :
    ∀ n, Free (eval w n (cleaned name collect freeze stmt test close)) := by
  intro n
  cases n with
  | zero => intro s v t h; cases h
  | succ n =>
    unfold cleaned
    rw [Cleanup.model]
    exact scopeFree (unary (unary (localFree w name)) n) (closeFree w stmt test close n)
#print axioms safeNext

-- A normalized fragment. Moving cleanup under the yield is NOT justified
-- by this result. No open-statement postcondition is preserved by default.
theorem arrayOuter {P : V → Prop}
    (entry : collectEntry P localName collect freeze w (enter s name statement))
    (allow : w.permits key w.self = true)
    (start : (invoke w ("yield:" ++ key) w.self [read s.locals arg]).run s =
      (.ok (.array [statement]),s))
    (cb : (yieldOne (eval w (n+1)) name statement
      (cleaned localName collect freeze stmt test close)).run s = (.ok (.ok answer),t))
    (pass : ∀ v h, w.send ("done:" ++ key) w.self [read s.locals arg,.array [answer]] t.heap =
      some (.ok v,h) → v = answer)
    (ok : Allows w (n+3) (.node "seq" "" [outer name key arg
        (cleaned localName collect freeze stmt test close)]) s (.normal v) u) :
    ∃ xs, v = .array xs ∧ ∀ x ∈ xs, P x :=
  typed (P:=fun v => ∃ xs, v = .array xs ∧ ∀ x ∈ xs, P x)
    (pre:=collectEntry P localName collect freeze)
    (fragment (stmt:=stmt) (test:=test) (close:=close) (k:="")) entry
    (fun y h j => False.elim (safeNext w localName collect freeze stmt test close (n+1) _ y h j))
    allow start cb pass ok
#print axioms arrayOuter
end YieldReturn
