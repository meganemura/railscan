import Body
open Body Lean

def valid : Nat → Body.Expr → Bool
  | 0, _ => false
  | n+1, .node op a xs =>
    let child := valid n
    let all := xs.all child
    match op, xs with
    | "nil", [] | "self", [] | "true", [] | "false", [] | "sym", [] | "str", [] => true
    | "get", [] | "field", [] => !a.isEmpty
    | "rescueCases", x :: first :: rest =>
      child x && (first :: rest).all fun
        | .node "handler" _ (action :: tests) => child action && tests.all fun
          | .node "matchError" k [pattern] => !k.isEmpty && child pattern
          | _ => false
        | _ => false
    | "mergeHash", parts | "mergeKeywords", parts => parts.all fun
        | .node "entry" "" [k,v] => child k && child v
        | .node "spread" k [x] => !k.isEmpty && child x
        | _ => false
    | "unpack", rhs :: first :: rest =>
      !a.isEmpty && child rhs && (first :: rest).all fun
        | .node "localSlot" k [] => !k.isEmpty && !k.startsWith "@"
        | .node "fieldSlot" k [] => k.startsWith "@" && k.length > 1 && !k.startsWith "@@"
        | _ => false
    | "definedField", [] => a.startsWith "@" && a.length > 1 && !a.startsWith "@@"
    | "int", [] => a.toInt?.isSome
    | "seq", _ | "array", _ => all
    | "interp", _ => !a.isEmpty && all
    | "hash", _ | "kwargs", _ => xs.length % 2 == 0 && all
    | "let", [_] | "put", [_] | "raise", [_] => !a.isEmpty && all
    | "return", [_] | "next", [_] | "break", [_] => all
    | "or", [_,_] | "and", [_,_] | "ensure", [_,_] | "rescue", [_,_] | "if", [_,_,_] => all
    | "literal", [.node "str" raw []] => !raw.isEmpty && !a.isEmpty
    | "range", [_,_] | "dispatch", _ | "exception", _ => !a.isEmpty && all
    | "sendBlock", r :: .node "bind" _ slots :: b :: es
    | "safeBlock", r :: .node "bind" _ slots :: b :: es =>
      !a.isEmpty && child r && child b && es.all child && slots.all fun
        | .node "slot" k [] => !k.isEmpty
        | _ => false
    | "constant", _ => xs.length ≤ 1 && !a.isEmpty && all
    | "call", _::_ | "safe_call", _::_ => !a.isEmpty && all
    | "setter", _::_::_ | "safe_setter", _::_::_ => !a.isEmpty && all
    | "mapSymbol", [r,.node "symbolSend" k []] => child r && !a.isEmpty && !k.isEmpty
    | "each", [r,.node "bind" _ [],b] | "transaction", [r,.node "bind" _ [],b]
    | "tap", [r,.node "bind" _ [],b] | "map", [r,.node "bind" _ [],b]
    | "select", [r,.node "bind" _ [],b] | "filter", [r,.node "bind" _ [],b]
    | "then", [r,.node "bind" _ [],b] | "find", [r,.node "bind" _ [],b]
    | "any?", [r,.node "bind" _ [],b]
    | "reject", [r,.node "bind" _ [],b] =>
      !a.isEmpty && child r && child b
    | "case", t::rest =>
      child t && rest.length % 2 == 1 && rest.zipIdx.all fun (e,i) =>
        if i % 2 == 1 || i+1 == rest.length then child e else
          match e with
          | .node "test" key [x] => !key.isEmpty && child x
          | _ => false
    | _, _ => false

def main : IO Unit := do
  let stdin ← IO.getStdin
  let mut count := 0
  repeat
    let line ← stdin.getLine
    if line.isEmpty then break
    let t ← IO.ofExcept (Json.parse line >>= fromJson? (α := Body.Expr))
    unless valid 128 t do throw (IO.userError s!"invalid IR at {count}")
    count := count+1
  IO.println count
