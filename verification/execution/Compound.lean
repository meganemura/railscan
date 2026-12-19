import Body
open Lean Body

def arithmetic : World where
  self := .obj 1
  permits k _ := k.endsWith ":each:0" || k.contains ":raise:"
  standardError _ := none
  rollback _ := none
  send k r args h := match r,args with
    | .num x,[.num y] =>
      if k.contains ":+:" then some (.ok (.num (x+y)),h) else none
    | .num _,[.null] =>
      if k.contains ":+:" then some (.error (.str "TypeError"),h) else none
    | _,_ => none

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let .ok e := Json.parse line >>= (fromJson? (α := Expr))
      | throw (IO.userError "bad tree")
    for xs in [[],[V.num 0],[V.num 1,V.num 2]] do
      let (o,s) := run arithmetic 64 e {locals := [("xs",.array xs)]}
      IO.println (toJson (o,Body.read s.locals "x")).compress
