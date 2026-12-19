import Body
open Lean Body

def fixture : World where
  self := .obj 0
  permits _ _ := false
  standardError _ := none
  rollback _ := none
  send k r args h := match args with
    | [x] => if r == .obj 0 && k.endsWith ":fwd:0" then
        some (.ok x,write h "@sent" (.bool true)) else none
    | _ => none

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let .ok e := Json.parse line >>= (fromJson? (α := Expr))
      | throw (IO.userError "bad tree")
    for b in [false,true] do
      let (o,s) := run fixture 64 e {locals := [("flag",.bool b)]}
      IO.println (toJson (o,Body.read s.heap "@sent")).compress
