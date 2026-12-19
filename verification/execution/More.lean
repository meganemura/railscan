import Clean
open Body
namespace Terminal
theorem cleanFor {α β : Type} (xs : List α) (start : β)
    (f : α → β → M (ForInStep β)) (ok : ∀ x ∈ xs, ∀ acc, Clean (f x acc)) :
    Clean (forIn xs start f) := by
  induction xs generalizing start with
  | nil => rw [List.forIn_nil]; exact pureClean _
  | cons x xs ih =>
    rw [List.forIn_cons]
    apply bind (ok x (by simp) start)
    intro step
    cases step with
    | done y => exact pureClean y
    | yield y => exact ih y fun z h => ok z (by simp [h])

theorem interpStable (k xs) (a : ∀ x ∈ xs, Stable x) :
    Stable (.node "interp" k xs) := by
  intro w n
  cases n with
  | zero => intro s v post h; cases h
  | succ n =>
    rw [eval]
    apply bind
    · apply cleanFor
      intro x hx acc
      apply bind (a x hx w n)
      intro y
      cases y <;> first | exact pureClean _ | apply bind (invokeClean w k _ [])
      all_goals intro z; cases z <;> intro s v post h <;> cases h
    · intro z; exact pureClean _

theorem captureRun (m : M V) (s : State) :
    (capture m).run s =
    match m.run s with
    | (.error .unknown,t) => (.error .unknown,t)
    | (x,t) => (.ok x,t) := by
  unfold capture
  simp only [tryCatch, tryCatchThe, MonadExceptOf.tryCatch, ExceptT.tryCatch, ExceptT.run,
    Bind.bind, ExceptT.bind, ExceptT.mk, StateT.bind]
  cases m s with
  | mk x t => cases x with
    | ok => rfl
    | error e => cases e <;> rfl

def SafeYield (p : Except Exit (Except Exit V)) : Prop :=
  match p with
  | .error (.ret _) | .ok (.error (.ret _)) => False
  | _ => True

theorem yielded {go : Expr → M V} {b : Expr} (x name s)
    (ok : Clean (go b)) : SafeYield ((yieldOne go name x b).run s).1 := by
  let entry := if name.isEmpty then s else {s with locals := write s.locals name x}
  have h : SafeYield ((capture (go b)).run entry).1 := by
    rw [captureRun]
    cases eq : (go b).run entry with
    | mk z t =>
      cases z with
      | ok => trivial
      | error e =>
        cases e with
        | ret v => exact False.elim (ok entry v t eq)
        | _ => trivial
  unfold entry at h
  unfold yieldOne
  have pre (f : State → M (Except Exit V)) :
      (get >>= f).run s = (f s).run s := rfl
  have changeState (f : State → State) (g : Unit → M (Except Exit V)) :
      (modify f >>= g).run s = (g ()).run (f s) := rfl
  rw [pre]
  cases hn : name.isEmpty <;> simp only [hn, Bool.false_eq_true, ite_false, ite_true, changeState] at *
  all_goals
    have stepY (m : M (Except Exit V)) (k : Except Exit V → M (Except Exit V)) (t : State) :
        (m >>= k).run t = (ExceptT.bindCont k (m.run t).1).run (m.run t).2 := rfl
    rw [stepY]
    generalize (capture (go b)).run _ = p at *
    obtain ⟨r,t⟩ := p
    cases r with
    | error e => cases e <;> first | trivial | exact h
    | ok z =>
      cases z with
      | ok => trivial
      | error e => cases e <;> first | trivial | exact h
theorem cleanNext {α : Type} (m : M (Except Exit V)) (k : Except Exit V → M α)
    (safe : ∀ s, SafeYield (m.run s).1)
    (next : ∀ z, SafeYield (.ok z) → Clean (k z)) : Clean (m >>= k) := by
  intro s v post h
  specialize safe s
  change (ExceptT.bindCont k (m.run s).1).run (m.run s).2 = _ at h
  cases eq : m.run s with
  | mk r t =>
    rw [eq] at h safe
    cases r with
    | ok z => exact next z safe t v post h
    | error e => cases e <;> cases h <;> exact safe

theorem mapStable {r b} (key name) (recv : Stable r) (body : Stable b) :
    Stable (.node "map" key [r,.node "bind" name [],b]) := by
  intro w n
  cases n with
  | zero => intro s v post h; cases h
  | succ n =>
    rw [eval]
    apply bind (recv w n)
    intro xs
    unfold block
    cases h : w.permits key xs <;> simp only [Bool.false_eq_true,ite_true,ite_false]
    · intro s v post h; cases h
    cases xs <;> try (intro s v post h; cases h)
    apply bind
    · apply cleanFor
      intro x hx acc
      apply cleanNext
      · exact fun s => yielded x name s (body w n)
      · intro z ok
        cases z with
        | error e => cases e <;> (intro s v post h; cases h) <;> exact ok
        | ok => intro s v post h; cases h
    · rintro ⟨opt,vs⟩
      cases opt <;> intro s v post h <;> cases h

def extended : Nat → Expr → Bool
  | 0,_ => false
  | n+1,e =>
    if check 128 e then true else
    match e with
    | .node "interp" _ xs => xs.all (extended n)
    | .node "seq" _ [x] => extended n x
    | .node "map" _ [r,.node "bind" _ [],b] => extended n r && extended n b
    | .node "call" _ (r::args) => extended n r && args.all (extended n)
    | .node "or" _ [l,r] => extended n l && extended n r
    | .node "if" _ [t,l,r] => extended n t && extended n l && extended n r
    | _ => false

theorem extendedSound (n) : ∀ e, extended n e = true → Stable e := by
  induction n with
  | zero => intro e h; cases h
  | succ n ih =>
    intro e ok
    rw [extended.eq_def] at ok
    dsimp only at ok
    split at ok
    · exact checked _ _ (by assumption)
    split at ok
    · exact interpStable _ _ fun x hx => ih x (List.all_eq_true.mp ok x hx)
    · intro w fuel
      cases fuel with
      | zero => intro s v post h; cases h
      | succ f => exact ih _ ok w f
    · simp only [Bool.and_eq_true] at ok
      exact mapStable _ _ (ih _ ok.1) (ih _ ok.2)
    · simp only [Bool.and_eq_true] at ok
      exact callStable _ _ _ (ih _ ok.1) fun x hx => ih x (List.all_eq_true.mp ok.2 x hx)
    · simp only [Bool.and_eq_true] at ok
      intro w fuel
      cases fuel with
      | zero => intro s v post h; cases h
      | succ f =>
        rw [eval]
        apply bind (ih _ ok.1 w f)
        intro x
        split
        · exact pureClean _
        · exact ih _ ok.2 w f
    · simp only [Bool.and_eq_true] at ok
      intro w fuel
      cases fuel with
      | zero => intro s v post h; cases h
      | succ f =>
        rw [eval]
        apply bind (ih _ ok.1.1 w f)
        intro x
        split
        · exact ih _ ok.1.2 w f
        · exact ih _ ok.2 w f
    · contradiction
#print axioms extendedSound
end Terminal
