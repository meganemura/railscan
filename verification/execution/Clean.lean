import Terminal
open Body
namespace Terminal

def Clean {α : Type} (m : M α) :=
  ∀ s v post, m.run s ≠ (.error (.ret v),post)

theorem bind {α β : Type} {m : M α} {k : α → M β}
    (a : Clean m) (b : ∀ x, Clean (k x)) : Clean (m >>= k) := by
  intro s v post h
  change (ExceptT.bindCont k (m.run s).1).run (m.run s).2 = _ at h
  cases eq : m.run s with
  | mk z t =>
    rw [eq] at h
    cases z with
    | ok x => exact b x t v post h
    | error e =>
      change (Except.error e,t) = (Except.error (.ret v),post) at h
      cases h
      exact a s v post eq

theorem pureClean {α : Type} (x : α) : Clean (pure x) := by
  intro s v post h; cases h

theorem invokeClean (w k r args) : Clean (invoke w k r args) := by
  intro s v post bad
  change (finish (w.send k r args s.heap)).run s = _ at bad
  cases e : w.send k r args s.heap with
  | none => rw [e] at bad; cases bad
  | some p =>
    rw [e] at bad
    obtain ⟨a,h⟩ := p
    cases a <;> cases bad

def Stable (e : Expr) := ∀ w n, Clean (eval w n e)
theorem many (w n) (xs : List Expr) (ok : ∀ x ∈ xs, Stable x) :
    Clean (xs.mapM (eval w n)) := by
  induction xs with
  | nil => exact pureClean []
  | cons x xs ih =>
    rw [List.mapM_cons]
    exact bind (ok x (by simp) w n) fun v =>
      bind (ih fun y hy => ok y (by simp [hy])) fun rest => pureClean (v::rest)

theorem callStable (k r args) (a : Stable r) (b : ∀ x ∈ args, Stable x) :
    Stable (.node "call" k (r::args)) := by
  intro w n
  cases n with
  | zero => intro s v post h; cases h
  | succ n =>
    exact bind (a w n) fun v => bind (many w n args b) fun vs => invokeClean w k v vs

theorem noReturn {r args} (hr : Stable r) (ha : ∀ x ∈ args, Stable x) :
    NoRet w s r args := by
  intro n
  have h : Clean (inputs w n r args) :=
    bind (hr w n) fun v => bind (many w n args ha) fun vs => pureClean (v,vs)
  exact h s

def check : Nat → Expr → Bool
  | 0,_ => false
  | n+1,.node op _ xs =>
    match op,xs with
    | "self",[] | "nil",[] | "true",[] | "false",[] | "sym",[] | "str",[]
    | "get",[] | "field",[] | "int",[] => true
    | "constant",_ | "array",_ | "hash",_ | "kwargs",_ | "call",_::_ => xs.all (check n)
    | _,_ => false

theorem children {n} (ih : ∀ e, check n e = true → Stable e)
    {xs : List Expr} (ok : xs.all (check n) = true) :
    ∀ x ∈ xs, Stable x := fun x hx => ih x (List.all_eq_true.mp ok x hx)

theorem checked (n) : ∀ e, check n e = true → Stable e := by
  induction n with
  | zero => intro e ok; cases ok
  | succ n ih =>
    rintro ⟨op,a,xs⟩ ok
    simp only [check] at ok
    split at ok
    all_goals try contradiction
    case h_14 =>
      apply callStable
      · exact ih _ (List.all_eq_true.mp ok _ (by simp))
      · exact fun x h => ih _ (List.all_eq_true.mp ok _ (by simp [h]))
    all_goals
      intro w fuel
      cases fuel
      · intro s v post h; cases h
      rename_i fuel
    case h_10.succ => exact bind (many w fuel _ (children ih ok)) fun vs => invokeClean w a w.self vs
    case h_11.succ => exact bind (many w fuel _ (children ih ok)) fun vs => pureClean (V.array vs)
    case h_12.succ => exact bind (many w fuel _ (children ih ok)) fun vs => pureClean (V.hash false vs)
    case h_13.succ => exact bind (many w fuel _ (children ih ok)) fun vs => pureClean (V.hash true vs)
    case h_9.succ =>
      intro s v post h
      cases hdec : decimal a with
      | none => simp [eval,hdec] at h; cases h
      | some i => simp [eval,hdec] at h; cases h
    all_goals intro s v post h; cases h

theorem verified {args : List Expr} (hr : check 128 r = true) (ha : args.all (check 128) = true)
    (ok : Allows w n (direct k r args) s (.normal v) post) :
    ∃ recv argv before, w.send k recv argv before = some (.ok v,post.heap) :=
  terminal (noReturn (checked 128 r hr) (children (checked 128) ha)) ok

#print axioms verified
end Terminal
