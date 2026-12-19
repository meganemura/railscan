import Terminal
open Body
namespace TailExit

def sequence (go : Expr → M V) (xs : List Expr) : M V := do
  let mut result := V.null
  for x in xs do result ← go x
  return result

theorem snoc (go : Expr → M V) (xs : List Expr) (last : Expr) :
    sequence go (xs ++ [last]) = (sequence go xs >>= fun _ => go last) := by
  simp [sequence]

theorem splitSeq (w : World) (n : Nat) (xs : List Expr) (last : Expr) :
    eval w (n+1) (.node "seq" "" (xs ++ [last])) =
    (sequence (eval w n) xs >>= fun _ => eval w n last) := by
  cases xs with
  | nil => simp [sequence]; rfl
  | cons h tail =>
    rw [← snoc]
    cases tail <;> rfl

theorem lastStep {w n xs last s v t}
    (ok : Allows w (n+1) (.node "seq" "" (xs ++ [last])) s (.normal v) t) :
    (sequence (eval w n) xs).run s = (.error (.ret v),t) ∨
    ∃ x u, (sequence (eval w n) xs).run s = (.ok x,u) ∧ Allows w n last u (.normal v) t := by
  have eq := ok.1
  unfold run at eq
  rw [splitSeq,Terminal.step] at eq
  cases h : (sequence (eval w n) xs).run s with
  | mk ans u =>
    rw [h] at eq
    cases ans with
    | ok x => exact .inr ⟨x,u,rfl,eq,by simp⟩
    | error e =>
      cases e with
      | ret x => cases eq; exact .inl rfl
      | _ => cases eq

theorem localExit {w n xs k s v t}
    (ok : Allows w (n+2) (.node "seq" "" (xs ++ [.node "get" k []])) s (.normal v) t) :
    (sequence (eval w (n+1)) xs).run s = (.error (.ret v),t) ∨
    (∃ x, (sequence (eval w (n+1)) xs).run s = (.ok x,t)) ∧ Body.read t.locals k = v := by
  rcases lastStep ok with early | ⟨x,u,hu,last⟩
  · exact .inl early
  · have eq := last.1
    change (Outcome.normal (Body.read u.locals k),u) = (Outcome.normal v,t) at eq
    cases eq
    exact .inr ⟨⟨x,hu⟩,rfl⟩

theorem conditional {w n pred yes no s v t}
    (ok : Allows w (n+1) (.node "if" "" [pred,yes,no]) s (.normal v) t) :
    (eval w n pred).run s = (.error (.ret v),t) ∨
    ∃ x u, (eval w n pred).run s = (.ok x,u) ∧
      Allows w n (if truthy x then yes else no) u (.normal v) t := by
  have eq := ok.1
  have shape : eval w (n+1) (.node "if" "" [pred,yes,no]) =
      (eval w n pred >>= fun x => if truthy x then eval w n yes else eval w n no) := rfl
  unfold run at eq
  rw [shape,Terminal.step] at eq
  cases h : (eval w n pred).run s with
  | mk ans u =>
    rw [h] at eq
    cases ans with
    | ok x =>
      refine .inr ⟨x,u,rfl,?_,by simp⟩
      cases ht : truthy x <;> simp [ht,run] at eq ⊢ <;> exact eq
    | error e =>
      cases e with
      | ret x => cases eq; exact .inl rfl
      | _ => cases eq
#print axioms lastStep
#print axioms localExit
#print axioms conditional

theorem explicit (w n x s) :
    run w (n+1) (.node "return" "" [x]) s = run w n x s := by
  have shape : eval w (n+1) (.node "return" "" [x]) =
      (eval w n x >>= fun v => throw (.ret v)) := rfl
  unfold run
  rw [shape,Terminal.step]
  cases (eval w n x).run s with
  | mk ans u =>
    cases ans with
    | ok => rfl
    | error e => cases e <;> rfl

theorem call {w n k r args s v t}
    (ok : Allows w (n+2) (Terminal.direct k r args) s (.normal v) t) :
    (Terminal.inputs w n r args).run s = (.error (.ret v),t) ∨
    ∃ recv argv u, (Terminal.inputs w n r args).run s = (.ok (recv,argv),u) ∧
      w.send k recv argv u.heap = some (.ok v,t.heap) := by
  have h := ok.1
  rw [Terminal.reduce,Terminal.step] at h
  cases e : (Terminal.inputs w n r args).run s with
  | mk ans u =>
    rw [e] at h
    cases ans with
    | error ex =>
      cases ex with
      | ret x => cases h; exact .inl rfl
      | _ => cases h
    | ok p =>
      obtain ⟨r,as⟩ := p
      refine .inr ⟨r,as,u,rfl,?_⟩
      change Terminal.outcome ((finish (w.send k r as u.heap)).run u) = _ at h
      cases f : w.send k r as u.heap with
      | none => rw [f] at h; cases h
      | some p =>
        rw [f] at h
        obtain ⟨z,heap⟩ := p
        cases z with
        | error => cases h
        | ok val => cases h; rfl
#print axioms explicit
#print axioms call
end TailExit
