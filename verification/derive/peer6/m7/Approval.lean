import ScalarCore
import CorrelatedCore
open Body Terminal
namespace Approval

def getVar (k : String) := Expr.node "get" k []
def storeIf (flag k arg : String) :=
  Expr.node "if" "" [getVar flag,
    .node "seq" "" [.node "setter" k [.node "self" "" [],getVar arg]],.node "nil" "" []]

theorem frame (flag k arg) : ∀ n, Correlated.Frame (eval w n (storeIf flag k arg)) := by
  intro n
  match n with
  | 0 => intro s v t h; cases h
  | n+1 =>
    unfold storeIf getVar
    rw [eval]
    apply Correlated.keep
    · cases n <;> intro s v t h <;> cases h; rfl
    intro b
    split
    · match n with
      | 0 | 1 | 2 => intro s v t h; cases h
      | n+3 =>
        rw [eval]
        rw [eval]
        apply Correlated.keep
        · intro s v t h; cases h; rfl
        intro rv
        apply Correlated.keep
        · rw [List.mapM_cons]
          apply Correlated.keep
          · intro s v t h; cases h; rfl
          intro av
          simp only [List.mapM_nil,pure_bind]
          exact Correlated.fixed _
        intro vs
        dsimp only
        split
        · apply Correlated.keep (Correlated.send _ _ _ _)
          intro z
          cases vs.getLast? <;> intro s v t h <;> cases h; rfl
        · exact Correlated.send _ _ _ _
    · cases n <;> intro s v t h <;> cases h; rfl

def body (pre : List Expr) (flag k arg : String) (rhs : Expr) :=
  Expr.node "seq" "" (pre ++ [.node "let" flag [rhs],storeIf flag k arg,getVar flag])

theorem suffix (h : Prefix.Runs w n (pre ++ rest) s t) :
    ∃ u, Prefix.Runs w n rest u t := by
  induction pre generalizing s with
  | nil => exact ⟨s,h⟩
  | cons x xs ih =>
    cases h with
    | more _ tail => exact ih tail

def check (pre : List Expr) (flag k arg : String) (rhs : Expr) :=
  (pre ++ [.node "let" flag [rhs],storeIf flag k arg]).all (Prefix.stablePrefix 32) &&
    Scalar.checkTy "bool" 32 rhs

theorem checked (good : check pre flag k arg rhs = true)
    (api : Scalar.API w (Scalar.keys 32 rhs))
    (ok : Allows w fuel (body pre flag k arg rhs) s (.normal v) t) :
    Scalar.has "bool" v := by
  simp only [check,Bool.and_eq_true] at good
  unfold body at ok
  have h := Prefix.tail (xs:=pre ++ [.node "let" flag [rhs],storeIf flag k arg])
    (last:=getVar flag) (fun x hx => Prefix.stable _ _ (List.all_eq_true.mp good.1 x hx))
    (by simpa only [List.append_assoc,List.cons_append,List.nil_append] using ok :
      Allows w fuel _ s (.normal v) t)
  obtain ⟨n,mid,rfl,ran,last⟩ := h
  obtain ⟨u,runs⟩ := suffix ran
  cases runs with
  | more assigned rest =>
    cases rest with
    | more effect stop =>
      cases stop
      have kept := frame _ _ _ _ _ _ _ effect
      cases n with
      | zero => cases assigned
      | succ n =>
        rw [eval,Terminal.step] at assigned
        cases eq : (eval w n rhs).run u with
        | mk res st =>
          rw [eq] at assigned
          cases res with
          | error => cases assigned
          | ok value =>
            cases assigned
            have typed := (Scalar.sound _ _ good.2 api n).2 u _ st eq
            have out := last.1
            change (Outcome.normal (read mid.locals flag),mid) = (Outcome.normal v,t) at out
            cases out
            rw [kept]
            simpa [Body.read,write] using typed
#print axioms checked

-- Only protocol-conforming input or omission. Rails presence alone does
-- not imply String: a nonempty array is also present.
inductive Entry : V → Prop
  | omitted : Entry .null
  | request (s) : Entry (.str s)

inductive Stage where | poll | judge | compare | normalize
inductive Reaches : Stage → V → Prop
  | endpoint : Entry x → Reaches .poll x
  | present : Reaches .poll x → x ≠ .null → Reaches .judge x
  | compare : Reaches .judge x → Reaches .compare x
  | normalize : Reaches .compare x → Reaches .normalize x
  | guardedLookup : Correlated.IsText x → Reaches .normalize x

theorem forward (h : Reaches stage x) : Correlated.Allowed (match stage with
    | .poll => true | _ => false) x := by
  induction h with
  | endpoint e =>
    cases e with
    | omitted => exact .inr ⟨rfl,rfl⟩
    | request s => exact .inl ⟨s,rfl⟩
  | present _ nonnil ih =>
    rcases ih with text|⟨_,nil⟩
    · exact .inl text
    · contradiction
  | compare _ ih | normalize _ ih => exact ih
  | guardedLookup h => exact .inl h

theorem outside : ∃ v, v ≠ V.null ∧ ¬ Correlated.IsText v :=
  ⟨.array [.str "x"],by simp,by simp [Correlated.IsText]⟩

def accepts : Expr → Bool
  | .node "seq" "" [p,.node "let" f [rhs],
      .node "if" "" [.node "get" g [],.node "seq" "" [.node "setter" k
        [.node "self" "" [],.node "get" arg []]],.node "nil" "" []],.node "get" last []] =>
    f == g && f == last && check [p] f k arg rhs
  | _ => false

theorem verified (h : accepts e = true)
    (api : ∀ p f k arg rhs, e = body [p] f k arg rhs → Scalar.API w (Scalar.keys 32 rhs))
    (ok : Allows w n e s (.normal v) t) : Scalar.has "bool" v := by
  unfold accepts at h
  split at h
  · simp only [Bool.and_eq_true,beq_iff_eq] at h
    obtain ⟨⟨rfl,rfl⟩,good⟩ := h
    exact checked good (api _ _ _ _ _ rfl) ok
  · contradiction
#print axioms verified
#print axioms forward
end Approval

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let [a,b,c] ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Expr))
    | throw (IO.userError "expected three bodies")
  unless Approval.accepts a && Scalar.checkTy "bool" 32 b &&
      Scalar.checkTy "::String" 32 c do throw (IO.userError "unsupported method")
  IO.println "bool bool ::String"
