import Body
open Body Lean

def fixture (enabled : Bool) : World where
  self := .obj 0
  permits _ _ := enabled
  send _ _ _ _ := none
  standardError _ := none
  rollback _ := none

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let .ok tree := Json.parse line >>= (fromJson? (α := Expr))
      | throw (IO.userError "invalid tree")
    for enabled in [true,false] do
      let (o,s) := run (fixture enabled) 64 tree {}
      IO.println (toJson [toJson o,toJson (Body.read s.heap "@seen")]).compress
