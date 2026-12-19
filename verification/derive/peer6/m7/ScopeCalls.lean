import CorrelatedCore
import TextCore
open Body Terminal Correlated
namespace ScopeCalls

-- Keep the actual values and state at the dispatch site.
theorem edge (no : NoRet w s r es)
    (ok : Allows w n (direct k r es) s (.normal v) post) :
    ∃ fuel recv argv mid, (inputs w fuel r es).run s = (.ok (recv,argv),mid) ∧
      w.send k recv argv mid.heap = some (.ok v,post.heap) := by
  have eq := ok.1
  match n with
  | 0 | 1 => cases eq
  | fuel+2 =>
    rw [Terminal.reduce,Terminal.step] at eq
    cases hi : (inputs w fuel r es).run s with
    | mk exit st =>
      rw [hi] at eq
      cases exit with
      | error e =>
        cases e with
        | ret val => exact False.elim (no fuel val st hi)
        | _ => cases eq
      | ok p =>
        refine ⟨fuel,p.1,p.2,st,hi,?_⟩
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

-- Caller and callee may have different self and local environments.
def Link (w : World) (k : String) (body : Expr) :=
  ∀ recv x rest h v after,
    w.send k recv (x::rest) h = some (.ok v,after) →
    ∃ callee fuel, ∃ entry exit : State, Uses callee body ∧ read entry.locals "scope" = x ∧
      entry.heap = h ∧ exit.heap = after ∧ Allows callee fuel body entry (.normal v) exit

def Argument (w : World) (s : State) (r : Expr) (es : List Expr) (nullable : Bool) :=
  ∀ n recv argv mid, (inputs w n r es).run s = (.ok (recv,argv),mid) →
    ∃ x rest, argv = x::rest ∧ Allowed nullable x

theorem transfer (bodyOK : Correlated.check body = true)
    (link : Link w k body) (arg : Argument w s r es nullable)
    (no : NoRet w s r es)
    (ok : Allows w n (direct k r es) s (.normal v) post) : Allowed nullable v := by
  obtain ⟨fuel,recv,argv,mid,ran,sent⟩ := edge no ok
  obtain ⟨x,rest,rfl,typed⟩ := arg _ _ _ _ ran
  obtain ⟨callee,depth,entry,exit,uses,bindArg,_,_,run⟩ := link _ _ _ _ _ _ sent
  exact Correlated.checked bodyOK uses run nullable (by rw [bindArg]; exact typed)
#print axioms transfer

theorem splitOk {α β : Type} {v : β} {m : M α} {k : α → M β}
    (h : (m >>= k).run s = (.ok v,t)) :
    ∃ x u, m.run s = (.ok x,u) ∧ (k x).run u = (.ok v,t) := by
  change (ExceptT.bindCont k (m.run s).1).run (m.run s).2 = _ at h
  cases eq : m.run s with
  | mk r u =>
    rw [eq] at h
    cases r with
    | error => cases h
    | ok x => exact ⟨x,u,rfl,h⟩

-- Only the heap after evaluating the receiver is relevant for the first
-- argument. Later keyword evaluations need not preserve the heap.
theorem firstArg
    (h : ∀ n u recv x t, (eval w n r).run s = (.ok recv,u) →
      (eval w n a).run u = (.ok x,t) → Allowed nullable x) :
    Argument w s r (a::es) nullable := by
  intro n recv argv mid ran
  unfold inputs at ran
  rw [List.mapM_cons] at ran
  obtain ⟨rv,u,recvr,rest⟩ := splitOk ran
  obtain ⟨av,_,argRun,final⟩ := splitOk rest
  obtain ⟨x,t,xa,tailRun⟩ := splitOk argRun
  obtain ⟨ys,_,_,out⟩ := splitOk tailRun
  cases final
  cases out
  exact ⟨_,_,rfl,h _ _ _ _ _ recvr xa⟩

theorem fieldArg
    (source : ∀ n u recv, (eval w n r).run s = (.ok recv,u) →
      Allowed nullable (read u.heap "@scope")) :
    Argument w s r (.node "field" "@scope" []::es) nullable := by
  apply firstArg
  intro n u recv x t recvr xa
  cases n with
  | zero => cases xa
  | succ n =>
    cases xa
    exact source _ _ _ recvr

theorem readerArg
    (source : ∀ h v h', w.send key w.self [] h = some (.ok v,h') → Allowed nullable v) :
    Argument w s r [.node "call" key [.node "self" "" []]] nullable := by
  apply firstArg
  intro n u recv x t recvr xa
  match n with
  | 0 | 1 => cases xa
  | n+2 =>
    change (finish (w.send key w.self [] u.heap)).run u = _ at xa
    cases eq : w.send key w.self [] u.heap with
    | none => rw [eq] at xa; cases xa
    | some z =>
      rw [eq] at xa
      obtain ⟨y,h⟩ := z
      cases y with
      | error => cases xa
      | ok => cases xa; exact source _ _ _ eq
#print axioms fieldArg
#print axioms readerArg

def clean (r : Expr) (es : List Expr) :=
  Choice.guardOK 32 r && es.all (Choice.guardOK 32)

theorem cleanInputs (h : clean r es = true) : NoRet w s r es := by
  simp only [clean,Bool.and_eq_true] at h
  exact noReturn (Choice.guardSound _ _ h.1)
    (fun x hx => Choice.guardSound _ _ (List.all_eq_true.mp h.2 x hx))

def reader (key : String) := Expr.node "call" key [.node "self" "" []]

theorem wrapper
    (bodyOK : Correlated.check body = true) (link : Link w k body)
    (source : ∀ h v h', w.send key w.self [] h = some (.ok v,h') → Allowed nullable v)
    (guard : clean r [reader key] = true)
    (ok : Allows w n (direct k r [reader key]) s (.normal v) post) : Allowed nullable v :=
  transfer bodyOK link (readerArg source) (cleanInputs guard) ok

def controller (c r : Expr) (k fallback : String) (es path : List Expr) :=
  Choice.branch c (direct k r (.node "field" "@scope" []::es))
    (.node "seq" "" [.node "constant" fallback path])

theorem action
    (bodyOK : Correlated.check body = true) (link : Link w k body)
    (fallbackOK : ∀ vs h v t, w.send fallback w.self vs h = some (.ok v,t) → IsText v)
    (pathOK : Choice.guardOK 32 (.node "seq" "" [.node "constant" fallback path]) = true)
    (source : ∀ d b mid u recv, (eval w d c).run s = (.ok b,mid) → truthy b = true →
      ∀ f, (eval w f r).run mid = (.ok recv,u) → Allowed nullable (read u.heap "@scope"))
    (guard : Choice.guardOK 32 c = true)
    (argsOK : clean r (.node "field" "@scope" []::es) = true)
    (ok : Allows w n (controller c r k fallback es path) s (.normal v) post) : Allowed nullable v := by
  obtain ⟨d,mid,b,ran,sel⟩ := Choice.selected (Choice.guardSound _ _ guard) ok
  split at sel
  · apply transfer bodyOK link _ (cleanInputs argsOK) sel
    exact fieldArg (fun f u recv => source _ _ _ u recv ran (by assumption) f)
  · left
    have h := TextExit.normalValue (Choice.guardSound _ _ pathOK) sel
    match d with
    | 0 | 1 => cases h
    | d+2 =>
      change ((path.mapM (eval w d) >>= fun vs => invoke w fallback w.self vs) : M V).run mid = _ at h
      obtain ⟨vs,u,_,sent⟩ := splitOk h
      change (finish (w.send fallback w.self vs u.heap)).run u = _ at sent
      cases eq : w.send fallback w.self vs u.heap with
      | none => rw [eq] at sent; cases sent
      | some z =>
        obtain ⟨res,after⟩ := z
        rw [eq] at sent
        cases res with
        | error => cases sent
        | ok => cases sent; exact fallbackOK _ _ _ _ eq
#print axioms wrapper
#print axioms action

def validate : Expr → Expr → Bool
  | .node "seq" "" [.node "call" k [r,.node "call" key [.node "self" "" []]]],
    .node "seq" "" [.node "if" "" [c,
      .node "seq" "" [.node "call" grant (a::.node "field" "@scope" []::es)],
      .node "seq" "" [.node "constant" fallback path]]] =>
    (k.splitOn ":")[3]? == some "without_admin" && (key.splitOn ":")[3]? == some "scope" &&
    (grant.splitOn ":")[3]? == some "grantable_scope" && (fallback.splitOn ":").reverse[1]? == some "READ" &&
    clean r [reader key] && Choice.guardOK 32 c && Choice.guardOK 32 (.node "seq" "" [.node "constant" fallback path]) && clean a (.node "field" "@scope" []::es)
  | _,_ => false

def ReaderEvidence (w : World) (x body : Expr) :=
  ∀ k r key, x = direct k r [reader key] →
    Link w k body ∧
    ∀ h v h', w.send key w.self [] h = some (.ok v,h') → Allowed true v

def ControllerEvidence (w : World) (s : State) (y body : Expr) :=
  ∀ c r k fallback es path, y = controller c r k fallback es path →
    Link w k body ∧
    (∀ vs h v t, w.send fallback w.self vs h = some (.ok v,t) → IsText v) ∧
    (∀ d b mid u recv, (eval w d c).run s = (.ok b,mid) → truthy b = true →
      ∀ f, (eval w f r).run mid = (.ok recv,u) → Allowed true (read u.heap "@scope"))

theorem checked (vx : validate x y = true) (aOK : Correlated.check a = true)
    (bOK : Correlated.check b = true)
    (src : ReaderEvidence w x a) (ctrl : ControllerEvidence w s y b)
    (ok : Allows w n x s (.normal v) post ∨ Allows w n y s (.normal v) post) :
    Allowed true v := by
  unfold validate at vx
  split at vx
  · simp only [Bool.and_eq_true] at vx
    rcases ok with run|run
    · obtain ⟨link,input⟩ := src _ _ _ rfl
      exact wrapper aOK link input vx.1.1.1.2 run
    · obtain ⟨link,constant,input⟩ := ctrl _ _ _ _ _ _ rfl
      exact action bOK link constant vx.1.2 input vx.1.1.2 vx.2 run
  · contradiction
#print axioms checked
end ScopeCalls

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let [a,b,x,y] ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Expr))
    | throw (IO.userError "expected two bodies and two callers")
  unless Correlated.check a && Correlated.check b && ScopeCalls.validate x y do
    throw (IO.userError "not applicable")
  IO.println "checked scope calls"
