import ScopeCore
open Body ScopeCalls
namespace Paired

def isNil : V → Bool
  | .null => true
  | _ => false

def Ids (v : V) := ∃ vs, v = V.array vs ∧ ∀ x ∈ vs, ∃ i, x = V.num i
def MaybeIds (v : V) := v = .null ∨ Ids v

def lookupVar (k : String) := Expr.node "get" k []
def probe (k var : String) := Expr.node "call" k [lookupVar var]
def different (a b ne : String) :=
  Expr.node "call" ne [probe a "editors",probe b "readers"]

def NilAPI (w : World) (k : String) :=
  ∀ x h v t, w.send k x [] h = some (.ok v,t) → v = .bool (isNil x)
def NeAPI (w : World) (k : String) :=
  ∀ a b h v t, w.send k (.bool a) [.bool b] h = some (.ok v,t) → v = .bool (a != b)

theorem invoked (ok : (invoke w k r es).run s = (.ok x,t)) :
    w.send k r es s.heap = some (.ok x,t.heap) ∧ t.locals = s.locals := by
  change (finish (w.send k r es s.heap)).run s = _ at ok
  cases eq : w.send k r es s.heap with
  | none => rw [eq] at ok; cases ok
  | some z =>
    rw [eq] at ok
    obtain ⟨res,heap⟩ := z
    cases res with
    | error => cases ok
    | ok => cases ok; exact ⟨rfl,rfl⟩

theorem tested (api : NilAPI w k)
    (ok : (eval w n (probe k var)).run s = (.ok x,t)) :
    x = .bool (isNil (Body.read s.locals var)) ∧ t.locals = s.locals := by
  match n with
  | 0 | 1 => cases ok
  | n+2 =>
    change (invoke w k (Body.read s.locals var) []).run s = _ at ok
    obtain ⟨sent,frame⟩ := invoked ok
    exact ⟨api _ _ _ _ sent,frame⟩

theorem aligned (left : NilAPI w a) (right : NilAPI w b) (neq : NeAPI w ne)
    (ok : (eval w n (different a b ne)).run s = (.ok x,t)) (fall : truthy x = false) :
    isNil (Body.read s.locals "editors") = isNil (Body.read s.locals "readers") ∧
    t.locals = s.locals := by
  cases n with
  | zero => cases ok
  | succ n =>
    unfold different at ok
    rw [eval] at ok
    obtain ⟨v,u,hv,rest⟩ := splitOk ok
    obtain ⟨rfl,kept⟩ := tested left hv
    obtain ⟨vs,mid,hvs,sent⟩ := splitOk rest
    rw [List.mapM_cons] at hvs
    obtain ⟨y,z,hy,tail⟩ := splitOk hvs
    obtain ⟨rfl,kept'⟩ := tested right hy
    cases tail
    obtain ⟨dispatch,frame⟩ := invoked sent
    have res := neq _ _ _ _ _ dispatch
    rw [res,kept] at fall
    refine ⟨?_,frame.trans (kept'.trans kept)⟩
    cases h : isNil (Body.read s.locals "editors") <;>
      cases g : isNil (Body.read s.locals "readers") <;>
      rw [h,g] at fall <;> first | rfl | cases fall
#print axioms aligned

def save (k : String) := Expr.node "call" k [.node "self" "" [],lookupVar "attributes"]
def pair := Expr.node "kwargs" "" [.node "sym" "editors" [],lookupVar "editors",
  .node "sym" "readers" [],lookupVar "readers"]

theorem keywords (ok : (eval w n pair).run s = (.ok x,t)) :
    x = .hash true [.sym "editors",Body.read s.locals "editors",
      .sym "readers",Body.read s.locals "readers"] := by
  match n with
  | 0 | 1 => cases ok
  | n+2 => cases ok; rfl

theorem paired (left : NilAPI w a) (right : NilAPI w b) (neq : NeAPI w ne)
    (ed : MaybeIds (Body.read s.locals "editors"))
    (rd : MaybeIds (Body.read s.locals "readers"))
    (test : (eval w n (different a b ne)).run s = (.ok x,t)) (fall : truthy x = false)
    (updated : (eval w m (save k)).run t = (.ok y,u))
    (present : (eval w j (lookupVar "editors")).run u = (.ok z,p)) (yes : truthy z = true)
    (actual : (eval w f pair).run p = (.ok argsV,final)) :
    ∃ l r, argsV = .hash true [.sym "editors",l,.sym "readers",r] ∧ Ids l ∧ Ids r := by
  obtain ⟨eq,st⟩ := aligned left right neq test fall
  have keep : u.locals = t.locals := by
    match m with
    | 0 | 1 => cases updated
    | m+2 =>
      change (invoke w k w.self [Body.read t.locals "attributes"]).run t = _ at updated
      exact (invoked updated).2
  cases j with
  | zero => cases present
  | succ j =>
    cases present
    rw [keywords actual,keep,st]
    change truthy (Body.read u.locals "editors") = true at yes
    rw [keep,st] at yes
    refine ⟨_,_,rfl,?_,?_⟩
    · rcases ed with nil|ids
      · rw [nil] at yes; cases yes
      · exact ids
    · rcases rd with nil|ids
      · rw [nil] at eq
        cases e : Body.read s.locals "editors" <;> rw [e] at eq yes <;> first | solve | cases yes | cases eq
      · exact ids
#print axioms paired

-- Removing the paired rejection allows the empty array (truthy in Ruby)
-- and nil to reach the same call.
theorem withoutGuard :
    MaybeIds (.array []) ∧ MaybeIds .null ∧ truthy (.array []) = true ∧ ¬ Ids .null := by
  exact ⟨.inr ⟨[],rfl,by simp⟩,.inl rfl,rfl,by simp [Ids]⟩

def matchesPath : Expr → Bool
  | .node "seq" "" [.node "if" "" [
       .node "call" ne [.node "call" a [.node "get" "editors" []],
                         .node "call" b [.node "get" "readers" []]],
       _,.node "if" "" [.node "call" saveKey [.node "self" "" [],.node "get" "attributes" []],
         .node "seq" "" [.node "if" "" [.node "get" "editors" [],
           .node "seq" "" [.node "call" target [.node "self" "" [],
             .node "kwargs" "" [.node "sym" "editors" [],.node "get" "editors" [],
               .node "sym" "readers" [],.node "get" "readers" []]]],_],.node "true" "" []],_]]] =>
    [ne,a,b,saveKey,target].map (fun k => (k.splitOn ":")[3]?.getD "") ==
      ["!=","nil?","nil?","update","update_access"]
  | _ => false
#print axioms withoutGuard

def EditorIds (v : V) :=
  ∃ xs, v = V.array xs ∧ ∀ x ∈ xs, x = .null ∨ ∃ i, x = V.num i

inductive Incoming : V → V → Prop
  | arrays : Ids editors → Ids readers → Incoming editors readers
  | demo : (userId = V.null ∨ ∃ i, userId = V.num i) → Incoming (.array [userId]) (.array [])

theorem unionInputs (h : Incoming editors readers) : EditorIds editors ∧ Ids readers := by
  cases h with
  | arrays ed rd =>
    obtain ⟨xs,rfl,ints⟩ := ed
    exact ⟨⟨xs,rfl,fun x hx => Or.inr (ints x hx)⟩,rd⟩
  | demo valid =>
    exact ⟨⟨_,rfl,by simpa using valid⟩,⟨_,rfl,by simp⟩⟩

theorem missingId : Incoming (.array [.null]) (.array []) ∧ ¬ Ids (.array [.null]) :=
  ⟨.demo (.inl rfl), by simp [Ids]⟩
#print axioms unionInputs
#print axioms missingId
end Paired

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let body ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := Expr))
  unless Paired.matchesPath body do throw (IO.userError "unmatched correlation")
  IO.println "paired"
