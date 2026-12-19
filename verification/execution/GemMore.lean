import Body
open Lean Body

def world (complete : Bool) : World where
  self := .obj 0
  permits _ _ := false
  standardError e := if complete then some (e == .str "RuntimeError") else none
  rollback _ := none
  send k r args h :=
    if k.contains ":KEY:" && complete then some (.ok (.str "a"),h)
    else if k.contains ":SYM:" then some (.ok (.sym "a"),h)
    else if k.contains ":boom:" then some (.error (.str "RuntimeError"),h)
    else if k.contains ":fatal:" then some (.error (.str "Exception"),h)
    else if k.contains ":+:" && r == .num 2 && args == [.num 5] then some (.ok (.num 7),h)
    else none

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let .ok tree := Json.parse line >>= (fromJson? (α := Expr))
      | throw (IO.userError "invalid tree")
    for complete in [true,false] do
      let (o,s) := run (world complete) 64 tree {heap := [("@x",.num 2)]}
      IO.println (toJson [toJson o,toJson (Body.read s.heap "@x")]).compress
