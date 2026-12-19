import Body
open Lean Body

def fixture (fail : Bool) : World where
  self := .obj 1
  permits _ _ := false
  standardError _ := none
  rollback _ := none
  send k r args h := Id.run do
    if r != .obj 1 then return none
    if args.isEmpty then
      for verb in ["GET","POST","PUT","PATCH","DELETE","HEAD","OPTIONS"] do
        if k.endsWith (":" ++ verb ++ ":1") then return some (.ok (.str verb),h)
    if k.endsWith ":request:0" then
      if let [.str verb,.str "here",.hash false []] := args then
        let out := if fail then Except.error (V.str "failure") else .ok (.str verb)
        return some (out,write h "verb" (.str verb))
    return none

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let .ok tree := Json.parse line >>= (fromJson? (α := Expr))
      | throw (IO.userError "invalid tree")
    for fail in [false,true] do
      let (o,s) := run (fixture fail) 32 tree
        {locals := [("uri",.str "here"),("opts",.hash false [])]}
      IO.println (toJson (o,Body.read s.heap "verb")).compress
