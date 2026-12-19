import Body
open Body
namespace DefinedField

def cache (key : String) (rhs : Expr) : Expr :=
  .node "seq" "" [
    .node "if" "" [.node "definedField" key [],.node "nil" "" [],
      .node "seq" "" [.node "put" key [rhs]]],
    .node "field" key []]

theorem query (w : World) (s : State) (key : String) (n : Nat) :
    (eval w (n+1) (.node "definedField" key [])).run s =
      (.ok (if (s.heap.lookup key).isSome then .str "instance-variable" else .null),s) := by
  change (match s.heap.lookup key with
    | some _ => (pure (V.str "instance-variable") : M V)
    | none => pure V.null).run s = _
  cases s.heap.lookup key <;> rfl

def conditional (key : String) (rhs : Expr) :=
  Expr.node "if" "" [.node "definedField" key [],.node "nil" "" [],
    .node "seq" "" [.node "put" key [rhs]]]

theorem branchHit (w : World) (s : State) (key : String) (v : V) (rhs : Expr) (n : Nat)
    (found : s.heap.lookup key = some v) :
    (eval w (n+2) (conditional key rhs)).run s = (.ok .null,s) := by
  change (ExceptT.bindCont (fun value : V =>
    if truthy value then pure V.null else
      eval w (n+1) (.node "seq" "" [.node "put" key [rhs]]))
      ((eval w (n+1) (.node "definedField" key [])).run s).1).run
      ((eval w (n+1) (.node "definedField" key [])).run s).2 = _
  rw [query,found]
  rfl

def pair (f : Expr → M V) (a b : Expr) : M V := do
  let mut result := V.null
  for x in [a,b] do result ← f x
  return result

theorem pairEq (f : Expr → M V) (a b : Expr) :
    pair f a b = (f a >>= fun _ => f b) := by simp [pair]

theorem hit (w : World) (s : State) (key : String) (v : V) (rhs : Expr) (n : Nat)
    (found : s.heap.lookup key = some v) :
    Allows w (n+3) (cache key rhs) s (.normal v) s := by
  refine ⟨?_,by simp⟩
  have h : eval w (n+3) (cache key rhs) =
      pair (eval w (n+2)) (conditional key rhs) (.node "field" key []) := rfl
  unfold run
  rw [h,pairEq]
  have step : (eval w (n+2) (conditional key rhs) >>= fun _ =>
      eval w (n+2) (.node "field" key [])).run s = (.ok v,s) := by
    change (ExceptT.bindCont (fun _ : V => eval w (n+2) (.node "field" key []))
      ((eval w (n+2) (conditional key rhs)).run s).1).run
      ((eval w (n+2) (conditional key rhs)).run s).2 = _
    rw [branchHit w s key v rhs n found]
    change (Except.ok (Body.read s.heap key),s) = _
    simp [Body.read,found]
  rw [step]
#print axioms hit

theorem miss (w : World) (s t : State) (key : String) (v : V) (rhs : Expr) (n : Nat)
    (absent : s.heap.lookup key = none)
    (ok : (eval w n rhs).run s = (.ok v,t)) :
    Allows w (n+4) (cache key rhs) s (.normal v) {t with heap := write t.heap key v} := by
  let post := {t with heap := write t.heap key v}
  have put : (eval w (n+1) (.node "put" key [rhs])).run s = (.ok v,post) := by
    change (ExceptT.bindCont (fun x : V => (do
      modify fun z => {z with heap := write z.heap key x}
      return x : M V)) ((eval w n rhs).run s).1).run ((eval w n rhs).run s).2 = _
    rw [ok]
    rfl
  have cond : (eval w (n+3) (conditional key rhs)).run s = (.ok v,post) := by
    change (ExceptT.bindCont (fun value : V =>
      if truthy value then pure V.null else
        eval w (n+2) (.node "seq" "" [.node "put" key [rhs]]))
        ((eval w (n+2) (.node "definedField" key [])).run s).1).run
        ((eval w (n+2) (.node "definedField" key [])).run s).2 = _
    rw [query,absent]
    exact put
  refine ⟨?_,by simp⟩
  have h : eval w (n+4) (cache key rhs) =
      pair (eval w (n+3)) (conditional key rhs) (.node "field" key []) := rfl
  unfold run
  rw [h,pairEq]
  have step : (eval w (n+3) (conditional key rhs) >>= fun _ =>
      eval w (n+3) (.node "field" key [])).run s = (.ok v,post) := by
    change (ExceptT.bindCont (fun _ : V => eval w (n+3) (.node "field" key []))
      ((eval w (n+3) (conditional key rhs)).run s).1).run
      ((eval w (n+3) (conditional key rhs)).run s).2 = _
    rw [cond]
    change (Except.ok (Body.read post.heap key),post) = _
    simp [Body.read,post,write]
  rw [step]
#print axioms miss
end DefinedField
