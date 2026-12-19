import ScopedCore
import ScopeCore
open Body Terminal ScopeCalls
namespace Commit

-- Abstract persistent state is separate from the interpreter's locals/heap.
-- Equality with the entry DB requires a distinct rollback premise.
inductive Final {DB : Type} (initial : DB) : V → DB → V → DB → Prop
  | applied (result pending) : Final initial result pending result pending
  | aborted (result pending) : Final initial result pending .null initial

theorem nullable (P : V → Prop) (step : Final initial result pending actual db)
    (typed : P result ∨ result = .null) : P actual ∨ actual = .null := by
  cases step with
  | applied => exact typed
  | aborted => exact .inr rfl

theorem ambiguous :
    Final (false,false) .null (true,false) .null (true,false) ∧
    Final (false,false) (.bool true) (true,true) .null (false,false) ∧
    (true,false) ≠ (false,false) := ⟨.applied ..,.aborted ..,by decide⟩

theorem scopedResult (shape : ScopedTxn.test body = true) (api : ScopedTxn.Update w body)
    (run : ScopedTxn.execute w fuel slot tx body s = (.normal result,t))
    (step : Final initial result pending actual db) :
    actual = .bool true ∨ actual = .null :=
  nullable (fun x => x = .bool true) step (ScopedTxn.checked shape api run)

theorem direct (shape : EditTxn.accepts e = true) (api : EditTxn.contract w e)
    (run : Allows w fuel e s (.normal result) t)
    (step : Final initial result pending actual db) :
    actual = .bool true ∨ actual = .null :=
  nullable (fun x => x = .bool true) step (EditTxn.checked shape api run)
#print axioms ambiguous
#print axioms scopedResult
#print axioms direct

def pair (k var : String) :=
  Expr.node "array" "" [.node "call" k [.node "get" var []],.node "get" var []]

def Tuple (A R : V → Prop) (v : V) := ∃ a r, v = .array [a,r] ∧ A a ∧ R r

theorem tuple {A R : V → Prop} {w : World} {s : State} (typed : R (Body.read s.locals var))
    (issue : ∀ r h a t, R r → w.send k r [] h = some (.ok a,t) → A a)
    (run : (eval w n (pair k var)).run s = (.ok v,t)) :
    Tuple A R v := by
  match n with
  | 0 | 1 | 2 => cases run
  | n+3 =>
    unfold pair at run
    rw [eval] at run
    obtain ⟨vs,_,values,last⟩ := splitOk run
    rw [List.mapM_cons] at values
    obtain ⟨a,u,send,rest⟩ := splitOk values
    change (invoke w k (Body.read s.locals var) []).run s = _ at send
    have frame := Correlated.send _ _ _ _ _ _ _ send
    have access : A a := by
      change (finish (w.send k (Body.read s.locals var) [] s.heap)).run s = _ at send
      cases he : w.send k (Body.read s.locals var) [] s.heap with
      | none => rw [he] at send; cases send
      | some z =>
        rw [he] at send
        obtain ⟨res,h⟩ := z
        cases res with
        | error => cases send
        | ok => cases send; exact issue _ _ _ _ typed he
    cases last
    cases rest
    exact ⟨_,_,rfl,access,by rw [frame]; exact typed⟩

theorem stored {R : V → Prop}
    (factory : ∀ n s r t, (eval w n rhs).run s = (.ok r,t) → R r)
    (steps : Prefix.Runs w n (xs ++ [.node "let" var [rhs]]) s mid) :
    R (Body.read mid.locals var) := by
  induction xs generalizing s with
  | cons x xs ih =>
    cases steps with
    | more _ rest => exact ih rest
  | nil =>
    cases steps with
    | more h tail =>
      cases tail
      cases n with
      | zero => cases h
      | succ n =>
        rw [eval] at h
        obtain ⟨r,t,run,last⟩ := splitOk h
        cases last
        simpa [Body.read,write] using factory _ _ _ _ run

def mint (xs : List Expr) (rhs : Expr) (var k : String) :=
  Expr.node "seq" "" ((xs ++ [.node "let" var [rhs]]) ++ [pair k var])

theorem redeem {A R : V → Prop} {w : World}
    (safe : ∀ e ∈ xs ++ [Expr.node "let" var [rhs]], Stable e)
    (no : EditTxn.NoSkip w (mint xs rhs var k))
    (factory : ∀ n s r t, (eval w n rhs).run s = (.ok r,t) → R r)
    (issue : ∀ r h a t, R r → w.send k r [] h = some (.ok a,t) → A a)
    (run : ScopedTxn.execute w fuel var tx (mint xs rhs var k) s = (.normal result,t))
    (step : Final initial result pending actual db) :
    Tuple A R actual ∨ actual = .null := by
  apply nullable _ step
  unfold ScopedTxn.execute at run
  cases eq : Body.run w fuel (EditTxn.txn tx (mint xs rhs var k)) (ScopedTxn.hide var s) with
  | mk o u =>
    rw [eq] at run
    cases run
    rcases EditTxn.exits no (s:=ScopedTxn.hide var s) (k:=tx) (fuel:=fuel)
      (v:=result) (t:=u) ⟨eq,by simp⟩ with nil|⟨n,ok⟩
    · exact .inr nil
    obtain ⟨d,mid,rfl,steps,last⟩ := Prefix.tail (last:=pair k var) safe ok
    have clean : Stable (.node "seq" "" [pair k var]) :=
      Choice.guardSound 32 _ (by rfl)
    have val := TextExit.normalValue clean last
    exact .inl (tuple (stored factory steps) issue (n:=d) val)
#print axioms redeem

open EditTxn
def Local {α : Type} (m : M α) := Plain m ∧ Clean m

theorem bindLocal {α β : Type} {m : M α} {k : α → M β}
    (h : Local m) (f : ∀ x, Local (k x)) : Local (m >>= k) :=
  ⟨bindPlain h.1 (fun x => (f x).1),Terminal.bind h.2 (fun x => (f x).2)⟩

theorem localList {xs : List Expr} {go : Expr → M V}
    (ok : ∀ x ∈ xs, Local (go x)) : Local (xs.mapM go) := by
  induction xs with
  | nil => exact ⟨(by intro s e t h; cases h),pureClean _⟩
  | cons x xs ih =>
    rw [List.mapM_cons]
    apply bindLocal (ok x (by simp))
    intro v
    apply bindLocal (ih (fun y hy => ok y (by simp [hy])))
    intro vs
    exact ⟨(by intro s e t h; cases h),pureClean _⟩

def localOK : Nat → Expr → Bool
  | 0,_ => false
  | n+1,e => match e with
    | .node "self" _ [] | .node "nil" _ [] | .node "str" _ [] | .node "sym" _ [] |
      .node "get" _ [] => true
    | .node "let" _ [x] | .node "seq" _ [x] => localOK n x
    | .node "if" _ [c,l,r] => localOK n c && localOK n l && localOK n r
    | .node "constant" _ xs | .node "exception" _ xs | .node "kwargs" _ xs |
      .node "array" _ xs => xs.all (localOK n)
    | .node "call" _ (r::es) => localOK n r && es.all (localOK n)
    | _ => false

theorem localSound (d) : ∀ e, localOK d e = true → ∀ n, Local (eval w n e) := by
  induction d with
  | zero => simp [localOK]
  | succ d ih =>
    intro e ok n
    cases n with
    | zero => constructor <;> intro s z t h <;> cases h; simp
    | succ n =>
      rw [localOK.eq_def] at ok
      dsimp only at ok
      split at ok
      all_goals try contradiction
      all_goals try exact ⟨(by intro s z t h; cases h),(by intro s v t h; cases h)⟩
      all_goals rw [eval]
      · apply bindLocal (ih _ ok n)
        intro v
        constructor <;> intro s z t h <;> cases h
      · exact ih _ ok n
      · simp only [Bool.and_eq_true] at ok
        apply bindLocal (ih _ ok.1.1 n)
        intro v
        split
        · exact ih _ ok.1.2 n
        · exact ih _ ok.2 n
      · apply bindLocal (localList (fun x hx => ih _ (List.all_eq_true.mp ok x hx) n))
        intro vs; exact ⟨sendPlain _ _ _ _,invokeClean _ _ _ _⟩
      · apply bindLocal (localList (fun x hx => ih _ (List.all_eq_true.mp ok x hx) n))
        intro vs
        apply bindLocal ⟨sendPlain _ _ _ _,invokeClean _ _ _ _⟩
        intro v
        constructor <;> intro s z t h <;> cases h; simp
      · apply bindLocal (localList (fun x hx => ih _ (List.all_eq_true.mp ok x hx) n))
        intro vs; constructor <;> intro s z t h <;> cases h
      · apply bindLocal (localList (fun x hx => ih _ (List.all_eq_true.mp ok x hx) n))
        intro vs; constructor <;> intro s z t h <;> cases h
      · simp only [Bool.and_eq_true] at ok
        apply bindLocal (ih _ ok.1 n)
        intro v
        apply bindLocal (localList (fun x hx => ih _ (List.all_eq_true.mp ok.2 x hx) n))
        intro vs; exact ⟨sendPlain _ _ _ _,invokeClean _ _ _ _⟩

theorem noSkip (pre : xs.all (localOK 32) = true) (endOK : localOK 32 last = true) :
    NoSkip w (.node "seq" "" (xs ++ [last])) := by
  intro n s v t
  cases n with
  | zero => constructor <;> intro h <;> cases h
  | succ n =>
    rw [Prefix.evalSeq]
    have ok : Local (Prefix.chain (eval w n) last xs) := by
      induction xs with
      | nil => exact localSound _ _ endOK _
      | cons x xs ih =>
        simp only [List.all_cons,Bool.and_eq_true] at pre
        rw [Prefix.chain]
        exact bindLocal (localSound _ _ pre.1 _) (fun _ => ih pre.2)
    exact ⟨fun h => (ok.1 _ _ _ h v).1 rfl,fun h => (ok.1 _ _ _ h v).2 rfl⟩

theorem mintResult {A R : V → Prop} {w : World}
    (checked : (xs ++ [Expr.node "let" var [rhs]]).all (localOK 32) = true)
    (factory : ∀ n s r t, (eval w n rhs).run s = (.ok r,t) → R r)
    (issue : ∀ r h a t, R r → w.send k r [] h = some (.ok a,t) → A a)
    (run : ScopedTxn.execute w fuel var tx (mint xs rhs var k) s = (.normal result,t))
    (step : Final initial result pending actual db) :
    Tuple A R actual ∨ actual = .null :=
  redeem (fun e he w' n => (localSound _ _ (List.all_eq_true.mp checked e he) (w:=w') n).2)
    (noSkip checked (last:=pair k var) (by rfl)) factory issue run step

def accepts : Expr → Bool
  | .node "seq" "" [.node "sendBlock" tx [.node "self" "" [],
      .node "bind" "" [.node "slot" var []],
      .node "seq" "" [a,b,.node "let" l [rhs],
        .node "array" "" [.node "call" k [.node "get" u []],.node "get" v []]]]] =>
    (tx.splitOn ":")[3]? == some "transaction" && var == l && l == u && u == v &&
    (k.splitOn ":")[3]? == some "issue_access_token!" &&
    (match rhs with | .node "call" g _ => (g.splitOn ":")[3]? == some "generate!" | _ => false) &&
    [a,b,.node "let" l [rhs]].all (localOK 32)
  | _ => false
#print axioms mintResult
end Commit

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Choice.Entry))
  IO.println (Lean.toJson ((rows.filter fun r => Commit.accepts r.expr).map (·.line))).compress
