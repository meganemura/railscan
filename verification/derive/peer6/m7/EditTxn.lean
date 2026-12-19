import PrefixCore
open Body Terminal
namespace EditTxn

def txn (k : String) (b : Expr) :=
  Expr.node "seq" "" [.node "transaction" k [.node "self" "" [],.node "bind" "" [],b]]

def NoSkip (w : World) (b : Expr) :=
  ∀ n s v t, (eval w n b).run s ≠ (.error (.brk v),t) ∧
    (eval w n b).run s ≠ (.error (.next v),t)

theorem exits (no : NoSkip w b)
    (ok : Allows w fuel (txn k b) s (.normal v) t) :
    v = .null ∨ ∃ n, Allows w n b s (.normal v) t := by
  have h := ok.1
  match fuel with
  | 0 | 1 | 2 => cases h
  | n+3 =>
    change outcome ((block (eval w (n+1)) w "transaction" k w.self "" b).run s) = _ at h
    unfold block at h
    cases perm : w.permits k w.self <;> simp only [perm,Bool.false_eq_true,ite_true,ite_false] at h
    · cases h
    simp only [show ("transaction" == "tap" || "transaction" == "then") = false from rfl,
      show ("transaction" == "transaction") = true from rfl,
      Bool.false_eq_true,ite_true,ite_false] at h
    rw [Terminal.step] at h
    have yd : (yieldOne (eval w (n+1)) "" .null b).run s =
        (ExceptT.bindCont (fun z => (match z with
          | .error (.next v) => pure (.ok v)
          | _ => pure z : M (Except Exit V))) ((capture (eval w (n+1) b)).run s).1).run
          ((capture (eval w (n+1) b)).run s).2 := rfl
    rw [yd,captureRun] at h
    cases eq : (eval w (n+1) b).run s with
    | mk z u =>
      rw [eq] at h
      cases z with
      | ok x =>
        cases h
        exact .inr ⟨n+1,by unfold Body.run; rw [eq]; rfl,by simp⟩
      | error e =>
        cases e with
        | unknown => cases h
        | brk x => exact False.elim ((no _ _ x _).1 eq)
        | next x => exact False.elim ((no _ _ x _).2 eq)
        | ret x =>
          cases h
          exact .inr ⟨n+1,by unfold Body.run; rw [eq]; rfl,by simp⟩
        | raised x =>
          change outcome ((match w.rollback x with
            | some true => pure V.null
            | some false => throw (Exit.raised x)
            | none => throw Exit.unknown : M V).run u) = _ at h
          cases hr : w.rollback x with
          | none => rw [hr] at h; cases h
          | some yes => rw [hr] at h; cases yes <;> cases h; exact .inl rfl
#print axioms exits

def Plain {α : Type} (m : M α) :=
  ∀ s e t, m.run s = (.error e,t) → (∀ v, e ≠ .brk v ∧ e ≠ .next v)

theorem bindPlain {α β : Type} {m : M α} {f : α → M β}
    (a : Plain m) (b : ∀ x, Plain (f x)) : Plain (m >>= f) := by
  intro s e t h
  change (ExceptT.bindCont f (m.run s).1).run (m.run s).2 = _ at h
  cases eq : m.run s with
  | mk z u =>
    rw [eq] at h
    cases z with
    | ok x => exact b x u e t h
    | error => cases h; exact a _ _ _ eq

theorem sendPlain (w k v es) : Plain (invoke w k v es) := by
  intro s e t h
  change (finish (w.send k v es s.heap)).run s = _ at h
  generalize w.send k v es s.heap = a at h
  match a with
  | none | some (.error _,_) | some (.ok _,_) => cases h; all_goals simp

def plain : Nat → Expr → Bool
  | 0,_ => false
  | n+1,e => match e with
    | .node "self" _ [] | .node "get" _ [] | .node "sym" _ [] => true
    | .node "let" _ [x] => plain n x
    | .node "kwargs" _ [x,y] => plain n x && plain n y
    | .node "call" _ [x] | .node "safe_call" _ [x] => plain n x
    | .node "call" _ [x,y] => plain n x && plain n y
    | _ => false

theorem simple (d) : ∀ e, plain d e = true → ∀ n, Plain (eval w n e) := by
  induction d with
  | zero => simp [plain]
  | succ d ih =>
    intro e h n
    cases n with
    | zero => intro s e t eq; cases eq; simp
    | succ n =>
      rw [plain.eq_def] at h
      dsimp only at h
      split at h
      · intro s e t eq; cases eq
      · intro s e t eq; cases eq
      · intro s e t eq; cases eq
      · rw [eval]
        apply bindPlain (ih _ h n)
        intro x s e t eq; cases eq
      · simp only [Bool.and_eq_true] at h
        rw [eval]
        apply bindPlain
        · rw [List.mapM_cons]
          apply bindPlain (ih _ h.1 n)
          intro x
          rw [List.mapM_cons]
          rw [bind_assoc]
          apply bindPlain (ih _ h.2 n)
          intro y s e t eq; cases eq
        · intro vs s e t eq; cases eq
      · rw [eval]
        apply bindPlain (ih _ h n)
        intro v; exact sendPlain _ _ _ _
      · rw [eval]
        apply bindPlain (ih _ h n)
        intro v
        cases v <;> simp [show "safe_call".endsWith "setter" = false from by decide +kernel] <;> first | exact sendPlain _ _ _ _ | intro s e t eq; cases eq
      · simp only [Bool.and_eq_true] at h
        rw [eval]
        apply bindPlain (ih _ h.1 n)
        intro v
        apply bindPlain
        · rw [List.mapM_cons]
          apply bindPlain (ih _ h.2 n)
          intro y s e t eq; cases eq
        · intro vs; exact sendPlain _ _ _ _
      · contradiction

theorem sequence (guard : xs.all (plain 32) = true) (tail : plain 32 last = true) :
    NoSkip w (.node "seq" "" (xs ++ [last])) := by
  intro n s v t
  cases n with
  | zero => constructor <;> intro h <;> cases h
  | succ n =>
    rw [Prefix.evalSeq]
    have clean : Plain (Prefix.chain (eval w n) last xs) := by
      induction xs with
      | nil => exact simple _ _ tail n
      | cons x xs ih =>
        simp only [List.all_cons,Bool.and_eq_true] at guard
        rw [Prefix.chain]
        exact bindPlain (simple _ _ guard.1 n) (fun _ => ih guard.2)
    constructor
    · intro h; exact (clean s _ _ h v).1 rfl
    · intro h; exact (clean s _ _ h v).2 rfl
#print axioms sequence

def accepts : Expr → Bool
  | .node "seq" "" [.node "transaction" _ [.node "self" "" [],.node "bind" "" [],
      .node "seq" "" [a,b,.node "call" k [r,x]]]] =>
    [a,b].all (plain 32) && [a,b].all (Prefix.stablePrefix 32) &&
    plain 32 (.node "call" k [r,x]) && Choice.guardOK 32 r && Choice.guardOK 32 x &&
    (k.splitOn ":")[3]? == some "update!"
  | _ => false

def contract (w : World) (e : Expr) :=
  ∀ tx a b k r x, e = txn tx (.node "seq" "" [a,b,.node "call" k [r,x]]) →
    ∀ recv args h v t, w.send k recv args h = some (.ok v,t) → v = .bool true ∨ v = .null

theorem checked (ready : accepts e = true) (api : contract w e)
    (run : Allows w fuel e s (.normal v) t) : v = .bool true ∨ v = .null := by
  unfold accepts at ready
  split at ready
  · rename_i tx a b k r x
    simp only [Bool.and_eq_true] at ready
    obtain ⟨⟨⟨⟨⟨pre,stable⟩,last⟩,recv⟩,arg⟩,_⟩ := ready
    rcases exits (k:=tx) (sequence (xs:=[a,b]) (last:=.node "call" k [r,x]) pre last) run with h|⟨_,h⟩
    · exact .inr h
    obtain ⟨_,_,_,_,done⟩ := Prefix.tail (xs:=[a,b]) (last:=.node "call" k [r,x])
      (fun y hy => Prefix.stable _ _ (List.all_eq_true.mp stable y hy)) h
    obtain ⟨rv,av,prior,sent⟩ := terminal (noReturn (Choice.guardSound _ _ recv)
      (args:=[x]) (by simpa using Choice.guardSound _ _ arg)) done
    exact api tx a b k r x rfl rv av prior _ _ sent
  · contradiction
#print axioms checked
end EditTxn

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Choice.Entry))
  IO.println (Lean.toJson ((rows.filter fun r => EditTxn.accepts r.expr).map (·.line))).compress
