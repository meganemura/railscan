import More
import ExitContract
open Body ExitContract
namespace HeadPaths

def accepts (sites : List String) : Nat → Expr → Bool
  | 0, _ => false
  | n+1, .node "seq" "" [x] => accepts sites n x
  | n+1, .node "seq" "" [_,x] => accepts sites n x
  | n+1, .node "if" "" [_,x,y] => accepts sites n x && accepts sites n y
  | _+1, .node "call" k (_ :: _) => sites.contains k
  | _, _ => false

def P (v : V) := v = .bool true

-- No statement about exceptions or intermediate writes. The early-exit
-- premise is local to tests, prefixes and argument evaluations.
inductive Guard (w : World) : Expr → Prop
  | single : Guard w x → Guard w (.node "seq" "" [x])
  | pair : (∀ n s, Early (TailExit.sequence (eval w n) [a]) s P) →
      Guard w x → Guard w (.node "seq" "" [a,x])
  | branch : (∀ n s, Early (eval w n test) s P) →
      Guard w x → Guard w y → Guard w (.node "if" "" [test,x,y])
  | call : (∀ n s, Early (Terminal.inputs w n r args) s P) →
      Guard w (.node "call" k (r::args))

def API (w : World) (sites : List String) :=
  ∀ k ∈ sites, ∀ r args h v t, w.send k r args h = some (.ok v,t) → P v

theorem sound (api : API w sites) (guard : Guard w e) :
    ∀ depth, accepts sites depth e = true → ∀ fuel s, Bound w fuel e s P := by
  induction guard with
  | single g ih =>
    intro d ok n s v t run
    cases d with
    | zero => contradiction
    | succ d =>
      cases n with
      | zero => cases run.1
      | succ n => exact ih d ok n s v t run
  | pair early g ih =>
    intro d ok n s v t run
    cases d with
    | zero => contradiction
    | succ d =>
      cases n with
      | zero => cases run.1
      | succ n => exact seqBound (early n s) (fun _ u _ => ih d ok n u) v t run
  | branch early g h ix iy =>
    intro d ok n s v t run
    cases d with
    | zero => contradiction
    | succ d =>
      rw [accepts,Bool.and_eq_true] at ok
      cases n with
      | zero => cases run.1
      | succ n =>
        refine branchBound (early n s) (fun a u _ => ?_) v t run
        split
        · exact ix d ok.1 n u
        · exact iy d ok.2 n u
  | @call r args k early =>
    intro d ok n s v t run
    cases d with
    | zero => contradiction
    | succ d =>
      rw [accepts,List.contains_iff_mem] at ok
      cases n with
      | zero => cases run.1
      | succ n => exact callBound (early n s) (fun recv argv _ _ => api k ok recv argv _) v t run
#print axioms sound

theorem forward (api : API w sites) (guard : Guard w callee)
    (cert : accepts sites depth callee = true)
    (bridge : ∀ r args h v t, w.send site r args h = some (.ok v,t) →
      ∃ fuel s post, Allows w fuel callee s (.normal v) post) :
    API w (site :: sites) := by
  intro k mem r args h v t call
  rcases List.mem_cons.mp mem with rfl | other
  · obtain ⟨fuel,s,post,exit⟩ := bridge r args h v t call
    exact sound api guard depth cert fuel s v post exit
  · exact api k other r args h v t call

def noReturn : Nat → Expr → Bool
  | 0, _ => false
  | n+1, .node op _ xs => op != "return" && xs.all (noReturn n)

def audit (c : List String × Expr × String) :=
  accepts c.1 16 c.2.1 && noReturn 64 c.2.1 && c.2.2 == "true"

theorem audited (guard : Guard w e) (api : API w sites)
    (ok : audit (sites,e,ty) = true) :
    ty = "true" ∧ ∀ n s, Bound w n e s P := by
  simp only [audit,Bool.and_eq_true,beq_iff_eq] at ok
  exact ⟨ok.2,sound api guard 16 ok.1.1⟩
#print axioms forward
#print axioms audited
open Terminal
def safe : Nat → Expr → Bool
  | 0,_ => false
  | n+1,e =>
    if extended 64 e then true else
    match e with
    | .node "setter" _ (r::xs) => extended 64 r && xs.all (extended 64)
    | .node "let" _ [x] => extended 64 x
    | .node "if" _ [t,l,r] => safe n t && safe n l && safe n r
    | .node "seq" _ [x] => safe n x
    | _ => false

theorem safeSound (n) : ∀ e, safe n e = true → Stable e := by
  induction n with
  | zero => simp [safe]
  | succ n ih =>
    intro e ok
    rw [safe.eq_def] at ok
    dsimp only at ok
    split at ok
    · exact extendedSound 64 _ (by assumption)
    split at ok
    · simp only [Bool.and_eq_true] at ok
      intro w fuel
      cases fuel with
      | zero => intro s v t h; cases h
      | succ f =>
        rw [eval]
        apply Terminal.bind (extendedSound 64 _ ok.1 w f)
        intro recv
        apply Terminal.bind (many w f _ (fun a h => extendedSound 64 a (List.all_eq_true.mp ok.2 a h)))
        intro args
        split
        case isFalse => exact invokeClean w _ recv args
        apply Terminal.bind (invokeClean w _ recv args)
        intro _
        split
        · exact pureClean _
        · intro s v t h; cases h
    · intro w fuel
      cases fuel with
      | zero => intro s v t h; cases h
      | succ f =>
        rw [eval]
        apply Terminal.bind (extendedSound 64 _ ok w f)
        intro x s v t h
        cases h
    · simp only [Bool.and_eq_true] at ok
      intro w fuel
      cases fuel with
      | zero => intro s v t h; cases h
      | succ f =>
        rw [eval]
        apply Terminal.bind (ih _ ok.1.1 w f)
        intro x
        split
        · exact ih _ ok.1.2 w f
        · exact ih _ ok.2 w f
    · intro w fuel
      cases fuel with
      | zero => intro s v t h; cases h
      | succ f => exact ih _ ok w f
    · contradiction

def guarded : Nat → Expr → Bool
  | 0,_ => false
  | n+1,e => match e with
    | .node "seq" "" [x] => guarded n x
    | .node "seq" "" [p,x] => safe 16 p && guarded n x
    | .node "if" "" [t,x,y] => safe 16 t && guarded n x && guarded n y
    | .node "call" _ (r::args) => extended 64 r && args.all (extended 64)
    | _ => false

theorem autoGuard (w : World) (n) : ∀ e, guarded n e = true → Guard w e := by
  induction n with
  | zero => simp [guarded]
  | succ n ih =>
    intro e ok
    rw [guarded.eq_def] at ok
    dsimp only at ok
    split at ok
    · exact .single (ih _ ok)
    · simp only [Bool.and_eq_true] at ok
      refine .pair ?_ (ih _ ok.2)
      intro f s v t ex
      have cl := safeSound 16 _ ok.1 w f
      simp [TailExit.sequence] at ex
      exact (cl s v t ex).elim
    · simp only [Bool.and_eq_true] at ok
      refine .branch ?_ (ih _ ok.1.2) (ih _ ok.2)
      intro f s v t ex
      exact (safeSound 16 _ ok.1.1 w f s v t ex).elim
    · simp only [Bool.and_eq_true] at ok
      refine .call ?_
      intro f s v t ex
      exact (Terminal.noReturn (extendedSound 64 _ ok.1)
        (fun x hx => extendedSound 64 _ (List.all_eq_true.mp ok.2 x hx)) f v t ex).elim
    · contradiction

def verify (c : List String × Expr × String) := audit c && guarded 16 c.2.1
theorem verified (api : API w sites) (ok : verify (sites,e,ty) = true) :
    ty = "true" ∧ ∀ n s, Bound w n e s P := by
  simp only [verify,Bool.and_eq_true] at ok
  obtain ⟨a,b⟩ := ok
  exact audited (autoGuard w 16 e b) api a
#print axioms verified
structure Pair where
  heads : List String
  site : String
  callee : Expr
  caller : Expr
  sourceType : String
  targetType : String
  deriving Lean.FromJson

def linked (p : Pair) :=
  !p.heads.contains p.site &&
  verify (p.heads,p.callee,p.sourceType) &&
  verify (p.site::p.heads,p.caller,p.targetType)

theorem compose (api : API w p.heads)
    (bridge : ∀ r args h v t, w.send p.site r args h = some (.ok v,t) →
      ∃ fuel s post, Allows w fuel p.callee s (.normal v) post)
    (ok : linked p = true) :
    (p.sourceType = "true" ∧ ∀ n s, Bound w n p.callee s P) ∧
    (p.targetType = "true" ∧ ∀ n s, Bound w n p.caller s P) := by
  simp only [linked,Bool.and_eq_true] at ok
  have src := verified api ok.1.2
  have more : API w (p.site::p.heads) := by
    intro k mem r args h v t call
    rcases List.mem_cons.mp mem with rfl | other
    · obtain ⟨fuel,s,post,exit⟩ := bridge r args h v t call
      exact src.2 fuel s v post exit
    · exact api k other r args h v t call
  exact ⟨src,verified more ok.2⟩
#print axioms compose
end HeadPaths

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  if args.length == 2 then
    let pairs ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List HeadPaths.Pair))
    IO.println (Lean.toJson (pairs.map HeadPaths.linked)).compress
    return
  let trees ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson?
    (α := List (List String × Body.Expr × String)))
  IO.println (Lean.toJson (trees.map HeadPaths.verify)).compress
