import ChoiceCore
open Body Terminal
namespace Prefix

def execSeq (go : Expr → M V) (es : List Expr) (init : V) : M V :=
  forIn es init fun e _ => do
    let v ← go e
    pure (.yield v)

def chain (go : Expr → M V) (last : Expr) : List Expr → M V
  | [] => go last
  | x::xs => go x >>= fun _ => chain go last xs

theorem asChain (go : Expr → M V) (last : Expr) (xs : List Expr) (init : V) :
    execSeq go (xs ++ [last]) init = chain go last xs := by
  induction xs generalizing init with
  | nil => simp [execSeq,chain]
  | cons x xs ih =>
    unfold execSeq at *
    simp only [List.cons_append,List.forIn_cons,chain,bind_assoc,pure_bind,ih]

theorem evalSeq (w n xs last) :
    eval w (n+1) (.node "seq" "" (xs ++ [last])) = chain (eval w n) last xs := by
  cases xs with
  | nil => rfl
  | cons x xs =>
    rw [← asChain _ _ _ .null]
    cases xs <;> simp only [List.cons_append,List.nil_append] <;>
      rw [eval] <;> simp [execSeq]

-- Track intermediate states. A send's receiver or heap after the prefix
-- need not agree with either at the method entry.
inductive Runs (w : World) (n : Nat) : List Expr → State → State → Prop
  | stop : Runs w n [] s s
  | more : (eval w n e).run s = (.ok v,mid) → Runs w n rest mid final →
      Runs w n (e::rest) s final

theorem peel (safe : ∀ x ∈ xs, Stable x)
    (ok : outcome ((chain (eval w n) last xs).run s) = (.normal v,post)) :
    ∃ mid, Runs w n xs s mid ∧ outcome ((eval w n last).run mid) = (.normal v,post) := by
  induction xs generalizing s with
  | nil => exact ⟨s,.stop,ok⟩
  | cons x xs ih =>
    rw [chain,Terminal.step] at ok
    cases eq : (eval w n x).run s with
    | mk val st =>
      rw [eq] at ok
      cases val with
      | error ex =>
        cases ex <;> cases ok
        exact False.elim (safe x (by simp) w n s _ st eq)
      | ok value =>
        obtain ⟨mid,prev,done⟩ := ih (fun e h => safe e (by simp [h])) ok
        exact ⟨mid,.more eq prev,done⟩

theorem tail (safe : ∀ x ∈ xs, Stable x)
    (ok : Allows w fuel (.node "seq" "" (xs ++ [last])) s (.normal v) post) :
    ∃ n mid, fuel = n+1 ∧ Runs w n xs s mid ∧
      Allows w fuel (.node "seq" "" [last]) mid (.normal v) post := by
  have h := ok.1
  cases fuel with
  | zero => cases h
  | succ n =>
    change outcome ((eval w (n+1) (.node "seq" "" (xs ++ [last]))).run s) = _ at h
    rw [evalSeq] at h
    obtain ⟨mid,run,done⟩ := peel safe h
    exact ⟨n,mid,rfl,run,done,by simp⟩
#print axioms tail

def stablePrefix : Nat → Expr → Bool
  | 0,_ => false
  | n+1,e => if Choice.guardOK 32 e then true else
    match e with
    | .node "put" _ [x] | .node "seq" _ [x] => stablePrefix n x
    | .node "setter" _ (r::args) => stablePrefix n r && args.all (stablePrefix n)
    | .node "if" _ [c,l,r] => stablePrefix n c && stablePrefix n l && stablePrefix n r
    | _ => false

theorem stable (d) : ∀ e, stablePrefix d e = true → Stable e := by
  induction d with
  | zero => simp [stablePrefix]
  | succ n ih =>
    intro e ok
    rw [stablePrefix.eq_def] at ok
    dsimp only at ok
    split at ok
    · exact Choice.guardSound _ _ (by assumption)
    split at ok
    all_goals try contradiction
    all_goals
      try simp only [Bool.and_eq_true] at ok
      intro w fuel
      cases fuel
      · intro s v post h; cases h
      rw [eval]
    · apply Terminal.bind (ih _ ok w _)
      intro x s v post h
      cases h
    · exact ih _ ok w _
    · apply Terminal.bind (ih _ ok.1 w _)
      intro x
      apply Terminal.bind (many w _ _ (fun y hy => ih _ (List.all_eq_true.mp ok.2 y hy)))
      intro vs
      dsimp only
      split
      · apply Terminal.bind (invokeClean _ _ _ _)
        intro z
        cases vs.getLast? <;> intro s v post h <;> cases h
      · exact invokeClean _ _ _ _
    · apply Terminal.bind (ih _ ok.1.1 w _)
      intro x
      split
      · exact ih _ ok.1.2 w _
      · exact ih _ ok.2 w _
#print axioms stable

def separate : Expr → Option (List Expr × Expr)
  | .node "seq" "" es =>
    match es.reverse with
    | last::rev => some (rev.reverse,last)
    | [] => none
  | _ => none

theorem recover (h : separate e = some (xs,last)) :
    e = .node "seq" "" (xs ++ [last]) := by
  unfold separate at h
  split at h
  · split at h
    · rename_i es t rev eq
      cases h
      have back := congrArg List.reverse eq
      simp at back
      rw [back]
    · contradiction
  · contradiction

def terminalOK (ty : String) (last : Expr) :=
  let e := Expr.node "seq" "" [last]
  Choice.accepts (Choice.decode ty) e || Choice.test ty e

def accepts (ty : String) (e : Expr) :=
  match separate e with
  | some (xs,last) => !xs.isEmpty && xs.all (stablePrefix 32) && terminalOK ty last
  | none => false

def obligations (w : World) (m : Choice.Member) (last : Expr) :=
  let e := Expr.node "seq" "" [last]
  Choice.premise w m e ∧
  ∀ c l r, e = Choice.branch c l r → Choice.premise w m l ∧ Choice.premise w m r

theorem checked (ok : accepts ty e = true)
    (calls : ∀ xs last, separate e = some (xs,last) → obligations w member last)
    (normal : Allows w fuel e s (.normal v) post) :
    Choice.admits member post.heap v (Choice.decode ty) := by
  unfold accepts at ok
  split at ok
  · rename_i xs last h
    have api := calls xs last h
    rw [recover h] at normal
    simp only [Bool.and_eq_true,terminalOK,Bool.or_eq_true] at ok
    obtain ⟨_,_,_,_,done⟩ :=
      tail (fun x hx => stable _ _ (List.all_eq_true.mp ok.1.2 x hx)) normal
    rcases ok.2 with a|b
    · exact Choice.arm a api.1 done
    · exact Choice.checked b api.2 done
  · contradiction
#print axioms checked
end Prefix

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Choice.Entry))
  let kept := rows.filter fun r => Prefix.accepts r.ty r.expr
  for r in kept do
    let some (_,last) := Prefix.separate r.expr | throw (IO.userError "missing tail")
    if Prefix.accepts r.ty (.node "seq" "" [.node "return" "" [.node "nil" "" []],last])
      then throw (IO.userError "escaped prefix")
  IO.println (Lean.toJson (kept.map (·.line))).compress
