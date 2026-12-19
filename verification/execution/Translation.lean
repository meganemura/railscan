import Body
open Body
namespace Translation

-- Ripper-side grammar. A message label includes its independently checked
-- source location; selection of the actual implementation stays in World.
inductive Source where
  | selfRef | nilLit | truth (value : Bool)
  | variable (key : String) | field (key : String)
  | short (stop : Bool) (left right : Source)
  | assign (fieldWrite : Bool) (key : String) (rhs : Source)
  | one (site : String) (arg : Source)
  | text (value : String)
  | interpolate (site : String) (first middle last : Source)
  | pair (first last : Source)
  | group (term : Source)
  | choose (test yes no : Source)
  | message (safe : Bool) (site : String) (receiver : Source)
  deriving Lean.FromJson

def lower : Source → Expr
  | .selfRef => .node "self" "" []
  | .nilLit => .node "nil" "" []
  | .truth b => .node (if b then "true" else "false") "" []
  | .variable k => .node "get" k []
  | .field k => .node "field" k []
  | .short stop l r => .node (if stop then "or" else "and") "" [lower l,lower r]
  | .assign f key rhs => .node (if f then "put" else "let") key [lower rhs]
  | .one k x => .node "call" k [.node "self" "" [],lower x]
  | .text s => .node "str" s []
  | .interpolate k a b c => .node "interp" k [lower a,lower b,lower c]
  | .pair a b => .node "seq" "" [lower a,lower b]
  | .group e => .node "seq" "" [lower e]
  | .choose t a b => .node "if" "" [lower t,lower a,lower b]
  | .message safe k r => .node (if safe then "safe_call" else "call") k [lower r]

def execute (w : World) : Nat → Source → M V
  | 0,_ => throw .unknown
  | _+1,.selfRef => pure w.self
  | _+1,.nilLit => pure .null
  | _+1,.truth b => pure (.bool b)
  | _+1,.variable k => do return read (← get).locals k
  | _+1,.field k => do return read (← get).heap k
  | n+1,.short stop l r => do
    let v ← execute w n l
    if truthy v == stop then return v
    execute w n r
  | n+1,.assign f key rhs => do
    let v ← execute w n rhs
    if f then
      modify fun s => {s with heap := write s.heap key v}
    else
      modify fun s => {s with locals := write s.locals key v}
    return v
  | n+1,.one k x => do
    let r ← execute w n .selfRef
    let args ← [execute w n x].mapM id
    invoke w k r args
  | _+1,.text s => pure (.str s)
  | n+1,.interpolate k a b c => do
    let mut result := ""
    for action in [execute w n a,execute w n b,execute w n c] do
      let v ← action
      match v with
      | .str s => result := result ++ s
      | _ =>
        let .str s ← invoke w k v [] | throw .unknown
        result := result ++ s
    return .str result
  | n+1,.pair a b => do
    let mut result := V.null
    for action in [execute w n a,execute w n b] do result ← action
    return result
  | n+1,.group e => execute w n e
  | n+1,.choose t a b => do
    if truthy (← execute w n t) then execute w n a else execute w n b
  | n+1,.message safe k r => do
    let v ← execute w n r
    if safe then
      if let .null := v then return .null
    invoke w k v []

theorem preservation (w : World) (n : Nat) (e : Source) :
    eval w n (lower e) = execute w n e := by
  induction n generalizing e with
  | zero => rfl
  | succ n ih =>
    cases e with
    | truth b => cases b <;> rfl
    | short stop l r =>
      cases stop
      · change (do
          let v ← eval w n (lower l)
          if truthy v == false then return v
          eval w n (lower r)) = _
        rw [ih,ih,execute]
      · change (do
          let v ← eval w n (lower l)
          if truthy v == true then return v
          eval w n (lower r)) = _
        rw [ih,ih,execute]
    | assign f key rhs => rw [execute, ← ih rhs]; cases f <;> rfl
    | one k x => rw [execute, ← ih x, ← ih .selfRef]; rfl
    | pair a b => rw [execute, ← ih a, ← ih b]; rfl
    | interpolate k a b c =>
      rw [execute, ← ih a, ← ih b, ← ih c]
      rfl
    | group e => change eval w n (lower e) = _; exact ih e
    | choose t a b =>
      change (do
        if truthy (← eval w n (lower t)) then eval w n (lower a) else eval w n (lower b)) = _
      rw [ih,ih,ih,execute]
    | message safe k r =>
      cases safe
      · change (eval w n (lower r) >>= fun v => invoke w k v []) = _
        rw [ih,execute]
        rfl
      · rw [execute]
        rw [← ih r]
        apply congrArg (fun f : V → M V => eval w n (lower r) >>= f)
        funext v
        have hs : "safe_call".endsWith "setter" = false := by decide +kernel
        cases v <;> simp [hs] <;> rfl
    | _ => rfl
#print axioms preservation
end Translation

namespace Translation
mutual
  def same : Expr → Expr → Bool
    | .node a b xs, .node c d ys => a == c && b == d && many xs ys
  def many : List Expr → List Expr → Bool
    | [], [] => true
    | x :: xs, y :: ys => same x y && many xs ys
    | _, _ => false
end

theorem exactTree (x : Expr) : ∀ y, same x y = true ↔ x = y := by
  induction x using Expr.rec
    (motive_2 := fun xs => ∀ ys, many xs ys = true ↔ xs = ys) with
  | node a b xs ih =>
    intro y
    cases y
    simp [same, ih, and_assoc]
  | nil => rename_i ys; cases ys <;> simp [many]
  | cons x xs i j => rename_i ys; cases ys <;> simp [many,i,j]

def accepts (e : Source) (ir : Expr) :=
  same ir (.node "seq" "" [lower e])

theorem checked (w : World) (n : Nat) (e : Source) (ir : Expr)
    (h : accepts e ir = true) : eval w (n+1) ir = execute w n e := by
  rw [(exactTree ir _).mp h, ← preservation]
  rfl

def observe (w : World) (n : Nat) (e : Source) (s : State) : Outcome × State :=
  let (out,t) := (execute w n e).run s
  match out with
  | .ok v | .error (.ret v) => (.normal v,t)
  | .error (.raised ex) => (.raised ex,t)
  | _ => (.unknown,t)

theorem bridge (w : World) (n : Nat) (e : Source) (ir : Expr)
    (h : accepts e ir = true) (s t : State) (o : Outcome) :
    Allows w (n+1) ir s o t ↔ observe w n e s = (o,t) ∧ o ≠ .unknown := by
  unfold Allows run
  rw [checked w n e ir h]
  rfl

#print axioms bridge
structure Input where
  src : Source
  ir : Expr
  deriving Lean.FromJson
end Translation

namespace Translation
def full (e : Source) (ir : Expr) := same ir (lower e)

theorem fullBridge (w : World) (n : Nat) (e : Source) (ir : Expr)
    (h : full e ir = true) (s t : State) (o : Outcome) :
    Allows w n ir s o t ↔ observe w n e s = (o,t) ∧ o ≠ .unknown := by
  unfold Allows run
  rw [(exactTree ir _).mp h, preservation]
  rfl
#print axioms fullBridge
end Translation
