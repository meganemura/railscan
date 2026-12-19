import Body
open Body
namespace Terminal

def direct (k : String) (r : Expr) (args : List Expr) : Expr :=
  .node "seq" "" [.node "call" k (r :: args)]

def inputs (w : World) (n : Nat) (r : Expr) (args : List Expr) : M (V × List V) := do
  let recv ← eval w n r
  let argv ← args.mapM (eval w n)
  return (recv,argv)

def NoRet (w : World) (s : State) (r : Expr) (args : List Expr) :=
  ∀ n v post, (inputs w n r args).run s ≠ (.error (.ret v),post)

def outcome (p : Except Exit V × State) : Outcome × State :=
  match p.1 with
  | .ok v | .error (.ret v) => (.normal v,p.2)
  | .error (.raised e) => (.raised e,p.2)
  | _ => (.unknown,p.2)


theorem reduce (w : World) (n : Nat) (k : String) (r : Expr) (args : List Expr) (s : State) :
    run w (n+2) (direct k r args) s =
    outcome ((do let p ← inputs w n r args; invoke w k p.1 p.2 : M V).run s) := by
  change outcome ((do
    let recv ← eval w n r
    let argv ← args.mapM (eval w n)
    invoke w k recv argv : M V).run s) = _
  simp [inputs,bind_assoc]

theorem step {α : Type} (m : M α) (k : α → M V) (s : State) :
    (m >>= k).run s =
      match m.run s with
      | (.ok x,t) => (k x).run t
      | (.error e,t) => (.error e,t) := by
  change (ExceptT.bindCont k (m.run s).1).run (m.run s).2 = _
  cases (m.run s) with
  | mk a t => cases a <;> rfl

theorem terminal {w s r args k n v post}
    (no : NoRet w s r args)
    (ok : Allows w n (direct k r args) s (.normal v) post) :
    ∃ recv argv before, w.send k recv argv before = some (.ok v,post.heap) := by
  have eq := ok.1
  match n with
  | 0 | 1 =>
    change (Outcome.unknown,s) = (Outcome.normal v,post) at eq
    cases eq
  | fuel+2 =>
    rw [reduce,step] at eq
    cases hi : (inputs w fuel r args).run s with
    | mk exit st =>
      rw [hi] at eq
      cases exit with
      | error e =>
        cases e with
        | ret val => exact False.elim (no fuel val st hi)
        | _ => cases eq
      | ok p =>
        refine ⟨p.1,p.2,st.heap,?_⟩
        change outcome ((finish (w.send k p.1 p.2 st.heap)).run st) = _ at eq
        cases h : w.send k p.1 p.2 st.heap with
        | none => rw [h] at eq; cases eq
        | some response =>
          rw [h] at eq
          obtain ⟨result,heap⟩ := response
          cases result with
          | error => cases eq
          | ok x =>
            change (Outcome.normal x,{st with heap := heap}) = (Outcome.normal v,post) at eq
            cases eq
            rfl
#print axioms terminal
end Terminal
