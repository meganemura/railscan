import SourceExits
import Lean.Data.Json
open Sigfactory.SourceExits
namespace Body

inductive Expr where
  | node (op arg : String) (xs : List Expr)
  deriving Lean.FromJson

inductive V where
  | null | bool (b : Bool) | num (i : Int) | str (s : String) | sym (s : String)
  | obj (id : Nat) | array (vs : List V) | hash (keyword : Bool) (entries : List V)
  deriving BEq, Lean.ToJson, Repr

def truthy (v : V) : Bool := truth (match v with
  | .null => .nilValue
  | .bool b => .boolean b
  | _ => .object 0)

abbrev Map := List (String × V)
def read (m : Map) (k : String) := (m.lookup k).getD V.null
def write (m : Map) (k : String) (v : V) := (k,v) :: m.filter (·.1 != k)
structure State where
  locals : Map := []
  heap : Map := []

inductive Exit where
  | raised (ex : V) | ret (v : V) | next (v : V) | brk (v : V) | unknown

-- None is a missing edge. The oracle is responsible for receiver identity,
-- keyword binding and returning the post-state even on exceptional exits.
structure World where
  self : V
  send : String → V → List V → Map → Option (Except V V × Map)
  permits : String → V → Bool
  standardError : V → Option Bool
  rollback : V → Option Bool

abbrev M := ExceptT Exit (StateM State)
def finish (answer : Option (Except V V × Map)) : M V := do
  let some (out,h) := answer | throw .unknown
  modify fun s => {s with heap := h}
  match out with
  | .ok v => pure v
  | .error e => throw (.raised e)

def invoke (w : World) (key : String) (r : V) (args : List V) : M V := do
  finish (w.send key r args (← get).heap)

def capture (x : M V) : M (Except Exit V) := do
  try return .ok (← x)
  catch e => match e with
    | .unknown => throw .unknown
    | _ => return .error e

def resume : Except Exit V → M V
  | .ok v => pure v
  | .error e => throw e

def branch (go : Expr → M V) (w : World) (v : V) : List Expr → M V
  | [fallback] => go fallback
  | .node "test" k [t] :: rhs :: rest => do
    let pattern ← go t
    if truthy (← invoke w k pattern [v]) then go rhs else branch go w v rest
  | _ => throw .unknown

def yieldOne (go : Expr → M V) (name : String) (arg : V) (b : Expr) : M (Except Exit V) := do
  let saved := (← get).locals.lookup name
  unless name.isEmpty do modify fun s => {s with locals := write s.locals name arg}
  let result ← capture (go b)
  unless name.isEmpty do
    modify fun s => {s with locals := match saved with
      | some old => write s.locals name old
      | none => s.locals.filter (·.1 != name)}
  match result with
  | .error (.next v) => return .ok v
  | _ => return result

def block (go : Expr → M V) (w : World) (kind key : String) (r : V)
    (name : String) (b : Expr) : M V := do
  unless w.permits key r do throw .unknown
  if kind == "tap" || kind == "then" then
    match ← yieldOne go name r b with
    | .error (.brk x) => return x
    | .error e => throw e
    | .ok x => return if kind == "then" then x else r
  else if kind == "transaction" then
    let out ← yieldOne go name .null b
    match out with
    | .error (.brk v) => return v
    | .error (.raised ex) =>
      match w.rollback ex with
      | some true => return .null
      | some false => throw (.raised ex)
      | none => throw .unknown
    | _ => resume out
  else
    let .array vs := r | throw .unknown
    let mut acc := []
    for v in vs do
      match ← yieldOne go name v b with
      | .error (.brk x) => return x
      | .error e => throw e
      | .ok x =>
        if kind == "find" && truthy x then return v
        if kind == "any?" && truthy x then return .bool true
        if kind == "map" then acc := x :: acc
        else if kind != "each" && (truthy x != (kind == "reject")) then acc := v :: acc
    if kind == "find" then return .null
    if kind == "any?" then return .bool false
    return if kind == "each" then r else .array acc.reverse

-- A structurally recursive decimal decoder also reduces in kernel examples.
def decimal (a : String) : Option Int := do
  let (negative,digits) := match a.toList with
    | '-' :: rest => (true,rest)
    | ds => (false,ds)
  if digits.isEmpty then return ← none
  let n ← digits.foldlM (fun acc c =>
    if 48 ≤ c.toNat ∧ c.toNat ≤ 57 then some (acc * 10 + (c.toNat - 48)) else none) 0
  return if negative then -Int.ofNat n else Int.ofNat n

-- Atomic only for simple slots with total, non-intercepted writes.
def scatter : List Expr → List V → State → Option State
  | [],_,s => some s
  | .node "localSlot" k [] :: rest,vs,s =>
    if k.isEmpty then none else
    scatter rest vs.tail {s with locals := write s.locals k (vs.head?.getD .null)}
  | .node "fieldSlot" k [] :: rest,vs,s =>
    if !k.startsWith "@" || k.startsWith "@@" || k.length < 2 then none else
    scatter rest vs.tail {s with heap := write s.heap k (vs.head?.getD .null)}
  | _,_,_ => none

def unpack (w : World) (key : String) (targets : List Expr) (value : V) : M V := do
  let values ← match value with
    | .array xs => pure xs
    | _ => do
      match ← invoke w key value [] with
      | .null => pure [value]
      | .array xs => pure xs
      | _ => throw .unknown
  unless w.permits ("slots:" ++ key) w.self do throw .unknown
  let some post := scatter targets values (← get) | throw .unknown
  set post
  return value

-- The site contract validates the class/module and dispatches ===.
def catches (go : Expr → M V) (w : World) (ex : V) : List Expr → M Bool
  | [] => pure false
  | .node "matchError" k [pattern] :: rest => do
    let cls ← go pattern
    if truthy (← invoke w k cls [ex]) then return true
    catches go w ex rest
  | _ => throw .unknown

def handle (go : Expr → M V) (w : World) (ex : V) : List Expr → M V
  | [] => throw (.raised ex)
  | .node "handler" name (action :: tests) :: rest => do
    let hit ← if tests.isEmpty then
        match w.standardError ex with
        | some b => pure b
        | none => throw .unknown
      else catches go w ex tests
    if hit then
      unless name.isEmpty do modify fun s => {s with locals := write s.locals name ex}
      go action
    else handle go w ex rest
  | _ => throw .unknown

-- Flat key/value entries preserve the insertion position on replacement.
def sameKey : V → V → Bool
  | .sym a,.sym b | .str a,.str b => a == b
  | _,_ => false

def insertPair (key value : V) : List V → Option (List V)
  | [] => some [key,value]
  | old :: previous :: rest =>
    if sameKey old key then some (old :: value :: rest)
    else (insertPair key value rest).map fun tail => old :: previous :: tail
  | [_] => none

def mergePairs (acc : List V) : List V → Option (List V)
  | [] => some acc
  | (key@(.sym _)) :: value :: rest | (key@(.str _)) :: value :: rest => do
    mergePairs (← insertPair key value acc) rest
  | _ => none

def expandHash (w : World) (key : String) (v : V) : M (List V) := do
  match v with
  | .hash _ xs => return xs
  | .null => return []
  | _ =>
    let .hash _ xs ← invoke w key v [] | throw .unknown
    return xs

def combine (go : Expr → M V) (w : World) (keyword : Bool) (parts : List Expr) : M V := do
  let mut acc := []
  for part in parts do
    let xs ← match part with
      | .node "entry" _ [k,v] => do pure [← go k,← go v]
      | .node "spread" key [e] => do expandHash w key (← go e)
      | _ => throw .unknown
    let some merged := mergePairs acc xs | throw .unknown
    acc := merged
  return .hash keyword acc

def eval (w : World) : Nat → Expr → M V
  | 0, _ => throw .unknown
  | fuel + 1, .node op a xs => do
    let go := eval w fuel
    match op, xs with
    | "nil", [] => return .null
    | "self", [] => return w.self
    | "true", [] => return .bool true
    | "false", [] => return .bool false
    | "str", [] => return .str a
    | "sym", [] => return .sym a
    | "int", [] =>
      let some i := decimal a | throw .unknown
      return .num i
    | "get", [] => return read (← get).locals a
    | "field", [] => return read (← get).heap a
    | "let", [x] =>
      let v ← go x
      modify fun s => {s with locals := write s.locals a v}
      return v
    | "put", [x] =>
      let v ← go x
      modify fun s => {s with heap := write s.heap a v}
      return v
    | "seq", [x] => go x
    | "seq", es =>
      let mut result := V.null
      for x in es do result ← go x
      return result
    | "array", es => return .array (← es.mapM go)
    | "hash", es | "kwargs", es => return .hash (op == "kwargs") (← es.mapM go)
    | "interp", es =>
      let mut result := ""
      for x in es do
        let v ← go x
        match v with
        | .str s => result := result ++ s
        | _ =>
          let .str s ← invoke w a v [] | throw .unknown
          result := result ++ s
      return .str result
    | "and", [l,r] | "or", [l,r] =>
      let v ← go l
      if truthy v == (op == "or") then return v
      go r
    | "if", [t,l,r] => if truthy (← go t) then go l else go r
    | "case", t :: rest => branch go w (← go t) rest
    | "literal", [.node "str" raw []] => invoke w a w.self [.str raw]
    | "dispatch", es | "range", es => invoke w a w.self (← es.mapM go)
    | "exception", es =>
      let args ← es.mapM go
      let _ ← invoke w a w.self args
      throw .unknown
    | "sendBlock", r :: .node "bind" name slots :: b :: es
    | "safeBlock", r :: .node "bind" name slots :: b :: es =>
      let recv ← go r
      if op == "safeBlock" && recv == .null then return .null
      let args ← es.mapM go
      unless w.permits a recv do throw .unknown
      -- The contract supplies a finite stream of unary yields before the
      -- first callback. Its completion receives all normal/next answers.
      let .array stream ← invoke w ("yield:" ++ a) recv args | throw .unknown
      let mut answers := []
      for x in stream do
        let saved := (← get).locals
        let names ← slots.mapM fun slot => do
          let .node "slot" k [] := slot | throw Exit.unknown
          pure k
        modify fun s => {s with locals := s.locals.filter fun kv => !names.contains kv.1}
        let result ← yieldOne go name x b
        modify fun s => {s with locals := saved.filter (fun kv => names.contains kv.1) ++ s.locals.filter (fun kv => !names.contains kv.1)}
        match result with
        | .error (.brk v) => return v
        | .error e => throw e
        | .ok v => answers := v :: answers
      invoke w ("done:" ++ a) recv (args ++ [.array answers.reverse])
    | "constant", es => invoke w a w.self (← es.mapM go)
    | "call", r :: es | "safe_call", r :: es | "setter", r :: es | "safe_setter", r :: es =>
      let recv ← go r
      if op == "safe_call" || op == "safe_setter" then
        if let .null := recv then return .null
      let args ← es.mapM go
      if op.endsWith "setter" then
        let _ ← invoke w a recv args
        let some x := args.getLast? | throw .unknown
        return x
      invoke w a recv args
    | "return", [x] => throw (.ret (← go x))
    | "next", [x] => throw (.next (← go x))
    | "break", [x] => throw (.brk (← go x))
    | "raise", [x] =>
      unless w.permits a w.self do throw .unknown
      throw (.raised (← go x))
    | "rescue", [x,h] =>
      match ← capture (go x) with
      | .error (.raised ex) =>
        match w.standardError ex with
        | some true => go h
        | some false => throw (.raised ex)
        | none => throw .unknown
      | other => resume other
    | "ensure", [x,z] =>
      let out ← capture (go x)
      let _ ← go z
      resume out
    | "mapSymbol", [r,.node "symbolSend" target []] =>
      let recv ← go r
      unless w.permits a recv do throw .unknown
      let .array vs := recv | throw .unknown
      return .array (← vs.mapM (fun v => invoke w target v []))
    | "each", [r,.node "bind" name [],b] | "transaction", [r,.node "bind" name [],b]
    | "tap", [r,.node "bind" name [],b] | "map", [r,.node "bind" name [],b]
    | "select", [r,.node "bind" name [],b] | "filter", [r,.node "bind" name [],b]
    | "then", [r,.node "bind" name [],b] | "find", [r,.node "bind" name [],b]
    | "any?", [r,.node "bind" name [],b]
    | "reject", [r,.node "bind" name [],b] =>
      block go w op a (← go r) name b
    | "mergeHash", parts => combine go w false parts
    | "mergeKeywords", parts => combine go w true parts
    | "rescueCases", x :: first :: rest =>
      match ← capture (go x) with
      | .error (.raised ex) => handle go w ex (first :: rest)
      | other => resume other
    | "unpack", rhs :: first :: rest => unpack w a (first :: rest) (← go rhs)
    | "definedField", [] =>
      match (← get).heap.lookup a with
      | some _ => return .str "instance-variable"
      | none => return .null
    | _, _ => throw .unknown

inductive Outcome where
  | normal (v : V) | raised (e : V) | unknown
  deriving Lean.ToJson

def run (w : World) (fuel : Nat) (t : Expr) (initial : State) : Outcome × State :=
  let (out,s) := ((eval w fuel t).run initial)
  match out with
  | .ok v | .error (.ret v) => (.normal v,s)
  | .error (.raised e) => (.raised e,s)
  | _ => (.unknown,s)

def Allows (w : World) (fuel : Nat) (t : Expr) (s : State) (o : Outcome) (post : State) :=
  run w fuel t s = (o,post) ∧ o ≠ .unknown

theorem missing (w : World) (k : String) (s : State) (r : V) (args : List V)
    (miss : w.send k r args s.heap = none) :
    (invoke w k r args).run s = (.error .unknown,s) := by
  change (finish (w.send k r args s.heap)).run s = _
  rw [miss]
  rfl

theorem postRaise (w : World) (k : String) (s : State) (r : V) (args : List V) (e : V) (h : Map)
    (hit : w.send k r args s.heap = some (.error e,h)) :
    (invoke w k r args).run s = (.error (.raised e),{s with heap := h}) := by
  change (finish (w.send k r args s.heap)).run s = _
  rw [hit]
  rfl
end Body
