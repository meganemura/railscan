import ParamsCore
import ScopeCore
open Body Terminal Correlated ScopeCalls
namespace ReRead

def lookup (p k key : String) := Expr.node "call" k
  [.node "call" p [.node "self" "" []],.node "sym" key []]

def guard (a : Expr) (check cls : String) :=
  Expr.node "call" check [a,.node "constant" cls []]

def program (a b : Expr) (check cls : String) :=
  Choice.branch (guard a check cls) (.node "seq" "" [b]) (.node "nil" "" [])

def ReadAt (w : World) (snapshot : State → V) (e : Expr) :=
  ∀ n s v t, (eval w n e).run s = (.ok v,t) → v = snapshot s ∧ snapshot t = snapshot s

def Preserves (w : World) (snapshot : State → V) (k : String) :=
  ∀ r args s v t, (invoke w k r args).run s = (.ok v,t) → snapshot t = snapshot s

def Test (w : World) (k : String) :=
  ∀ r args h v t, w.send k r args h = some (.ok v,t) → truthy v = true → IsText r

theorem tested (aOK : ReadAt w snap a)
    (stableClass : Preserves w snap cls) (stableTest : Preserves w snap k)
    (test : Test w k)
    (ran : (eval w n (guard a k cls)).run s = (.ok v,t)) (yes : truthy v = true) :
    IsText (snap t) := by
  match n with
  | 0 => cases ran
  | n+1 =>
    unfold guard at ran
    rw [eval] at ran
    obtain ⟨x,u,hx,rest⟩ := splitOk ran
    obtain ⟨vs,z,hvs,sent⟩ := splitOk rest
    rw [List.mapM_cons] at hvs
    obtain ⟨y,b,hy,tail⟩ := splitOk hvs
    cases tail
    cases n with
    | zero => cases hy
    | succ n =>
      change (invoke w cls w.self []).run u = _ at hy
      change (invoke w k x [y]).run z = _ at sent
      obtain ⟨eq,keep⟩ := aOK _ _ _ _ hx
      rw [stableTest _ _ _ _ _ sent,stableClass _ _ _ _ _ hy,keep,← eq]
      change (finish (w.send k x [y] z.heap)).run z = _ at sent
      cases he : w.send k x [y] z.heap with
      | none => rw [he] at sent; cases sent
      | some pair =>
        obtain ⟨res,out⟩ := pair
        rw [he] at sent
        cases res with
        | error => cases sent
        | ok => cases sent; exact test _ _ _ _ _ he yes

theorem checked (first : ReadAt w snap a) (second : ReadAt w snap b)
    (stableClass : Preserves w snap cls) (stableTest : Preserves w snap k)
    (test : Test w k) (cleanGuard : Stable (guard a k cls))
    (cleanRead : Stable (.node "seq" "" [b]))
    (run : Allows w n (program a b k cls) s (.normal v) post) : Allowed true v := by
  obtain ⟨d,mid,z,ran,sel⟩ := Choice.selected cleanGuard run
  split at sel
  · have text := tested first stableClass stableTest test ran (by assumption)
    have done := TextExit.normalValue cleanRead sel
    cases d with
    | zero => cases done
    | succ d =>
      rw [(second d mid v post done).1]
      exact .inl text
  · have h := sel.1
    cases d with
    | zero => cases h
    | succ =>
      change (Outcome.normal .null,mid) = (Outcome.normal v,post) at h
      cases h
      exact .inr ⟨rfl,rfl⟩
#print axioms checked

-- Same key, same receiver and same lookup implementation. A side effect
-- between reads invalidates the refinement.
def changed : World where
  self := .obj 1
  permits := fun _ _ => true
  standardError := fun _ => none
  rollback := fun _ => none
  send key _ _ h := match key with
    | "params" => some (.ok (.obj 2),h)
    | "[]" => some (.ok (Body.read h "state"),h)
    | "String" => some (.ok (.obj 3),h)
    | _ => some (.ok (.bool true),[("state",.bool false)])

theorem invalidated :
    Allows changed 9 (program (lookup "params" "[]" "state") (lookup "params" "[]" "state")
      "is_a?" "String") {heap:=[("state",.str "x")]} (.normal (.bool false))
      {heap:=[("state",.bool false)]} ∧ ¬ Allowed true (.bool false) :=
  ⟨⟨rfl,by simp⟩,by simp [Allowed,IsText]⟩

def name (k : String) := (k.splitOn ":")[3]?.getD ""

def accepts : Expr → Bool
  | .node "seq" "" [.node "if" "" [
      .node "call" k [.node "call" i [.node "call" p [.node "self" "" []],.node "sym" x []],
        .node "constant" cls []],
      .node "seq" "" [.node "call" j [.node "call" q [.node "self" "" []],.node "sym" y []]],
      .node "nil" "" []]] =>
    x == y && [k,i,p,cls,j,q].map name == ["is_a?","[]","params","String","[]","params"] &&
    Choice.guardOK 32 (guard (lookup p i x) k cls) &&
    Choice.guardOK 32 (.node "seq" "" [lookup q j y])
  | _ => false

def Evidence (w : World) (e : Expr) :=
  ∀ p q i j x k cls, e = program (lookup p i x) (lookup q j x) k cls →
    ∃ snap, ReadAt w snap (lookup p i x) ∧ ReadAt w snap (lookup q j x) ∧
      Preserves w snap cls ∧ Preserves w snap k ∧ Test w k

theorem verified (h : accepts e = true) (api : Evidence w e)
    (run : Allows w n e s (.normal v) post) : Allowed true v := by
  unfold accepts at h
  split at h
  · simp only [Bool.and_eq_true,beq_iff_eq] at h
    obtain ⟨⟨⟨rfl,_⟩,g⟩,r⟩ := h
    obtain ⟨_,a,b,c,d,t⟩ := api _ _ _ _ _ _ _ rfl
    exact checked a b c d t (Choice.guardSound _ _ g) (Choice.guardSound _ _ r) run
  · contradiction
#print axioms invalidated
#print axioms verified

open ParamsFlow

def mergeOK : Expr → Bool
  | .node "seq" "" [.node "call" m ((.node "call" h [p])::es)] =>
    name m == "merge" && name h == "to_h" && chainOK 32 p &&
      clean p [] && clean (.node "call" h [p]) es
  | _ => false

def mergeAPI (w : World) (par hash : Kind) (e : Expr) :=
  ∀ m h p es, e = direct m (.node "call" h [p]) es →
    Sites w par 32 p ∧ send w h par hash ∧ send w m hash hash

theorem merged {hash : Kind} (ready : mergeOK e = true) (api : mergeAPI w par hash e)
    (run : Allows w n e s (.normal v) post) : hash v := by
  unfold mergeOK at ready
  split at ready
  · simp only [Bool.and_eq_true] at ready
    obtain ⟨p,h,m⟩ := api _ _ _ _ rfl
    exact compose ready.2 (compose ready.1.2 (chain _ _ ready.1.1.2 p) h) m n s v post run
  · contradiction
#print axioms merged
end ReRead

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Choice.Entry))
  for check in [ReRead.accepts,ReRead.mergeOK] do
    IO.println (Lean.toJson ((rows.filter fun r => check r.expr).map (·.line))).compress
