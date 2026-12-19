import Body
open Body
namespace Branch

def Safe (P : V → Prop) (m : M V) : Prop :=
  ∀ s v post, (m.run s = (.ok v,post) ∨ m.run s = (.error (Exit.ret v),post)) → P v

theorem bindSafe (P : V → Prop) (m : M V) (k : V → M V)
    (early : ∀ s v post, m.run s = (.error (Exit.ret v),post) → P v)
    (next : ∀ v, Safe P (k v)) : Safe P (m >>= k) := by
  intro s v post h
  have eq : (m >>= k).run s =
      match m.run s with
      | (.ok x,t) => (k x).run t
      | (.error e,t) => (.error e,t) := by
    change (ExceptT.bindCont k (m.run s).1).run (m.run s).2 = _
    cases (m.run s) with
    | mk a t => cases a <;> rfl
  rw [eq] at h
  cases hm : m.run s with
  | mk a t =>
    rw [hm] at h
    cases a with
    | ok x => exact next x t v post h
    | error e =>
      rcases h with h|h <;> cases h
      exact early _ _ _ hm

def Good (w : World) (P : V → Prop) (e : Expr) :=
  ∀ n, Safe P (eval w n e)

def Guard (w : World) (P : V → Prop) (e : Expr) :=
  ∀ n s v post, (eval w n e).run s = (.error (Exit.ret v),post) → P v

theorem branch (test : Guard w P t) (yes : Good w P l) (no : Good w P r) :
    Good w P (.node "if" "" [t,l,r]) := by
  intro n
  cases n with
  | zero =>
    intro s v post h
    change (Except.error Exit.unknown,s) = (Except.ok v,post) ∨
      (Except.error Exit.unknown,s) = (Except.error (Exit.ret v),post) at h
    rcases h with h|h <;> cases h
  | succ n =>
    apply bindSafe P (eval w n t) (fun x => if truthy x then eval w n l else eval w n r) (test n)
    intro x
    split
    · exact yes n
    · exact no n

def BoolVal (v : V) := ∃ b, v = .bool b

def lit (b : Bool) : Expr := .node "seq" "" [.node (if b then "true" else "false") "" []]

theorem boolLit (w : World) (b : Bool) : Good w BoolVal (lit b) := by
  intro n s v post h
  have eq : (eval w n (lit b)).run s = (.error .unknown,s) ∨
      (eval w n (lit b)).run s = (.ok (.bool b),s) := by
    cases b <;> (match n with
      | 0 | 1 | _+2 => first | exact Or.inl rfl | exact Or.inr rfl)
  rcases eq with e|e <;> rw [e] at h <;> rcases h with h|h <;> cases h
  exact ⟨b,rfl⟩

theorem normal (good : Good w P e) (run : Allows w fuel e s (.normal v) post) : P v := by
  have h := run.1
  unfold Body.run at h
  apply good fuel s v post
  cases he : (eval w fuel e).run s with
  | mk a t =>
    rw [he] at h
    cases a with
    | ok x => cases h; exact Or.inl rfl
    | error e =>
      cases e <;> cases h
      exact Or.inr rfl

def nested (a b : Expr) := Expr.node "seq" "" [
  .node "if" "" [a,lit true,.node "if" "" [b,lit true,lit false]]]

theorem nestedBool (first : Guard w BoolVal a) (second : Guard w BoolVal b)
    (run : Allows w fuel (nested a b) s (.normal v) post) : BoolVal v := by
  have ok := branch first (boolLit w true) (branch second (boolLit w true) (boolLit w false))
  cases fuel with
  | zero =>
    have h := run.1
    change (Outcome.unknown,s) = (Outcome.normal v,post) at h
    cases h
  | succ n => exact normal (fuel:=n) ok run
#print axioms nestedBool
end Branch

namespace Branch
def extract : Expr → Option (Expr × Expr)
  | .node "seq" "" [.node "if" "" [a,.node "seq" "" [.node "true" "" []],
      .node "if" "" [b,.node "seq" "" [.node "true" "" []],
        .node "seq" "" [.node "false" "" []]]]] => some (a,b)
  | _ => none

theorem checked (ok : extract e = some (a,b)) (first : Guard w BoolVal a)
    (second : Guard w BoolVal b) (run : Allows w fuel e s (.normal v) post) : BoolVal v := by
  have eq : e = nested a b := by
    unfold extract at ok
    split at ok <;> cases ok <;> rfl
  rw [eq] at run
  exact nestedBool first second run
#print axioms checked

def maybeBool (v : V) := v = .null ∨ BoolVal v
def maybeInt (v : V) := v = .null ∨ ∃ i, v = .num i

theorem short (early : Guard w maybeBool l) (last : Good w maybeBool r) :
    Good w maybeBool (.node "and" "" [l,r]) := by
  intro n
  cases n with
  | zero =>
    intro s v post h
    change (Except.error Exit.unknown,s) = (Except.ok v,post) ∨
      (Except.error Exit.unknown,s) = (Except.error (Exit.ret v),post) at h
    rcases h with h|h <;> cases h
  | succ n =>
    apply bindSafe _ (eval w n l)
      (fun x => if truthy x == false then pure x else eval w n r) (early n)
    intro x
    split
    · rename_i hx
      intro s v post h
      change (Except.ok x,s) = (Except.ok v,post) ∨
        (Except.ok x,s) = (Except.error (Exit.ret v),post) at h
      rcases h with h|h <;> cases h
      cases x <;> simp [truthy,Sigfactory.SourceExits.truth,maybeBool,BoolVal] at hx ⊢
    · exact last n

theorem nilArm (w : World) : Good w maybeInt (.node "nil" "" []) := by
  intro n s v post h
  have eq : (eval w n (.node "nil" "" [])).run s = (.error .unknown,s) ∨
      (eval w n (.node "nil" "" [])).run s = (.ok .null,s) := by
    cases n <;> first | exact Or.inl rfl | exact Or.inr rfl
  rcases eq with e|e <;> rw [e] at h <;> rcases h with h|h <;> cases h
  exact Or.inl rfl

def obligation (w : World) (ty : String) (e : Expr) : Prop :=
  match ty,e with
  | "bool?",.node "seq" "" [.node "and" "" [l,r]] =>
    Guard w maybeBool l ∧ Good w maybeBool r
  | "::Integer | nil",.node "seq" "" [.node "if" "" [t,l,.node "nil" "" []]] =>
    Guard w maybeInt t ∧ Good w maybeInt l
  | _,_ => False

theorem optional (ok : obligation w ty e)
    (run : Allows w fuel e s (.normal v) post) :
    (ty = "bool?" ∧ maybeBool v) ∨ (ty = "::Integer | nil" ∧ maybeInt v) := by
  cases fuel with
  | zero =>
    have h := run.1
    change (Outcome.unknown,s) = (Outcome.normal v,post) at h
    cases h
  | succ n =>
    unfold obligation at ok
    split at ok
    · exact Or.inl ⟨rfl,normal (fuel:=n) (short ok.1 ok.2) run⟩
    · exact Or.inr ⟨rfl,normal (fuel:=n) (branch ok.1 ok.2 (nilArm w)) run⟩
    · contradiction
#print axioms optional

structure Row where
  line : Nat
  ir : Expr
  ty : String
  deriving Lean.FromJson
def eligible (r : Row) : Bool :=
  match r.ty,r.ir with
  | "bool?",.node "seq" "" [.node "and" "" [_,_]] => true
  | "::Integer | nil",.node "seq" "" [.node "if" "" [_,_,.node "nil" "" []]] => true
  | "bool",e => (extract e).isSome
  | _,_ => false
end Branch

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Branch.Row))
  unless rows.map (·.line) == [18,140,147,1032] &&
    rows.all Branch.eligible do
    throw (IO.userError "branch mismatch")
  IO.println "4 conditional branches (guard and terminal obligations)"
