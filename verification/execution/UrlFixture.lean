import Translation
open Lean Translation Body

def receiver (mode : String) : V :=
  if mode == "dispatch" then .obj 3 else if mode == "arity" then .obj 4 else .obj 1

def urlWorld (mode : String) : World where
  self := receiver mode
  send k r args h := Id.run do
    let mark := fun name => write h name (.bool true)
    if k.contains ":to_s:" && r == .obj 2 && args.isEmpty then
      return some (.ok (.num 3),mark "nonstring")
    if k.contains ":to_s:" && r == .null && args.isEmpty then
      return some (.ok (.str ""),mark "nil")
    if r != receiver mode then return none
    if k.endsWith ":host_with_port:0" && args.isEmpty && h.isEmpty then
      let value := match mode with
        | "bad" => V.obj 2
        | "direct" | "dispatch" => V.str "example.org:81"
        | "default" => V.str "example.org"
        | _ => V.null
      return some (.ok value,mark "first")
    if k.endsWith ":server_authority:2" && args.isEmpty && h.map Prod.fst == ["first"] then
      if mode == "raise" then return some (.error (.str "RuntimeError"),mark "raise")
      return some (.ok (if mode == "fallback" || mode == "arity" then .str "local" else .null),mark "server")
    if k.endsWith ":host_with_port:1" && h.map Prod.fst == ["server","first"] then
      if r == .obj 4 && args == [.str "local"] then return some (.error (.str "ArgumentError"),h)
      if r != .obj 1 then return none
      let wanted := if mode == "fallback" then V.str "local" else V.null
      if args == [wanted] then return some (.ok wanted,mark "second")
    if k.endsWith ":scheme:4" && args.isEmpty then
      let order := if ["direct","default","bad","dispatch"].contains mode then ["first"] else ["second","server","first"]
      if h.map Prod.fst == order then return some (.ok (.str "http"),mark "scheme")
    return none
  permits := fun _ _ => false
  standardError := fun _ => none
  rollback := fun _ => none

def main : IO Unit := do
  let line ← (← IO.getStdin).getLine
  let .ok row := Json.parse line >>= (fromJson? (α := Input))
    | throw (IO.userError "invalid witness")
  unless full row.src row.ir do throw (IO.userError "wrong translation")
  for mode in ["direct","default","bad","empty","fallback","raise","dispatch","arity"] do
    let (o,s) := observe (urlWorld mode) 64 row.src {}
    IO.println (toJson (o,(s.heap.map Prod.fst).reverse)).compress
