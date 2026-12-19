import ScopeCore
open Body Terminal ScopeCalls
namespace ParamsFlow

abbrev Kind := V → Prop

def send (w : World) (key : String) (receiver result : Kind) :=
  ∀ r args h v t, receiver r → w.send key r args h = some (.ok v,t) → result v

def Returns (w : World) (e : Expr) (ty : Kind) :=
  ∀ n s v t, Allows w n (.node "seq" "" [e]) s (.normal v) t → ty v

-- Types here are nominal (heap independent). Arguments can change the
-- heap between evaluating the receiver and dispatching the outer call.
theorem compose (safe : clean r es = true)
    (recv : Returns w r a) (api : send w k a b) :
    Returns w (.node "call" k (r::es)) b := by
  intro n s v t ok
  obtain ⟨fuel,x,args,mid,inputsOk,sent⟩ := edge (cleanInputs safe) ok
  unfold inputs at inputsOk
  obtain ⟨x',u,run,rest⟩ := splitOk inputsOk
  obtain ⟨_,_,_,fin⟩ := splitOk rest
  cases fin
  apply api _ _ _ _ _ _ sent
  exact recv (fuel+1) s _ u ⟨by
    change outcome ((eval w fuel r).run s) = _
    rw [run]
    rfl,by simp⟩

theorem base (safe : clean r es = true)
    (api : send w k (fun _ => True) b) :
    Returns w (.node "call" k (r::es)) b := by
  intro n s v t ok
  obtain ⟨x,args,h,sent⟩ := terminal (cleanInputs safe) ok
  exact api _ _ _ _ _ trivial sent

def method (k : String) := (k.splitOn ":")[3]?.getD ""

def chainOK : Nat → Expr → Bool
  | 0,_ => false
  | n+1,e => match e with
    | .node "call" k (r::es) =>
      clean r es && (method k == "permit" ||
        (method k == "with_defaults" && chainOK n r))
    | _ => false

def Sites (w : World) (ty : Kind) : Nat → Expr → Prop
  | 0,_ => False
  | n+1,e => match e with
    | .node "call" k (r::_) =>
      if method k == "permit" then send w k (fun _ => True) ty
      else send w k ty ty ∧ Sites w ty n r
    | _ => False

theorem chain (d) : ∀ e, chainOK d e = true → Sites w ty d e → Returns w e ty := by
  induction d with
  | zero => simp [chainOK]
  | succ n ih =>
    intro e good api
    rw [chainOK.eq_def] at good
    dsimp only at good
    split at good
    · simp only [Bool.and_eq_true,Bool.or_eq_true] at good
      rename_i k r es
      change (if method k == "permit" then send w k (fun _ => True) ty else send w k ty ty ∧ Sites w ty n r) at api
      split at api
      · exact base good.1 api
      · exact compose good.1 (ih _ (good.2.resolve_left (by assumption)).2 api.2) api.1
    · contradiction
#print axioms chain

def ArgContract (w : World) (k : String) (a b : Kind) :=
  ∀ recv x rest h v t, a x → w.send k recv (x::rest) h = some (.ok v,t) → b v

theorem first (safe : clean r (a::es) = true)
    (input : Returns w a α) (contract : ArgContract w k α β) :
    Returns w (.node "call" k (r::a::es)) β := by
  intro n s v t ok
  obtain ⟨fuel,rv,vs,mid,ran,sent⟩ := edge (cleanInputs safe) ok
  unfold inputs at ran
  rw [List.mapM_cons] at ran
  obtain ⟨_,_,_,rest⟩ := splitOk ran
  obtain ⟨_,_,argv,fin⟩ := splitOk rest
  obtain ⟨_,_,value,tail⟩ := splitOk argv
  obtain ⟨_,_,_,out⟩ := splitOk tail
  cases fin
  cases out
  apply contract _ _ _ _ _ _ _ sent
  apply input (fuel+1)
  exact ⟨by
    change outcome ((eval w fuel a).run _) = _
    rw [value]
    rfl,by simp⟩

def accepts : Expr → Bool
  | .node "seq" "" [.node "call" k (r::a::es)] =>
    if method k == "uploaded_files_only" then clean r (a::es) && chainOK 32 a
    else chainOK 32 (.node "call" k (r::a::es))
  | _ => false

def evidence (w : World) (ty : Kind) : Expr → Prop
  | .node "seq" "" [.node "call" k (r::a::es)] =>
    if method k == "uploaded_files_only" then ArgContract w k ty ty ∧ Sites w ty 32 a
    else Sites w ty 32 (.node "call" k (r::a::es))
  | _ => False

theorem checked (h : accepts e = true) (api : evidence w ty e)
    (ok : Allows w n e s (.normal v) t) : ty v := by
  unfold accepts at h
  split at h
  · rename_i k r a es
    change (if method k == "uploaded_files_only" then ArgContract w k ty ty ∧ Sites w ty 32 a
      else Sites w ty 32 (.node "call" k (r::a::es))) at api
    split at h
    · rw [ite_eq_left (by assumption)] at api
      simp only [Bool.and_eq_true] at h
      exact first h.1 (chain _ _ h.2 api.2) api.1 n s v t ok
    · rw [ite_eq_right (by assumption)] at api
      exact chain _ _ h api n s v t ok
  · contradiction
#print axioms checked
end ParamsFlow
def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Choice.Entry))
  IO.println (Lean.toJson ((rows.filter fun r => ParamsFlow.accepts r.expr).map (·.line))).compress
