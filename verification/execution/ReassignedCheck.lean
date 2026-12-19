import Body
import Translation
import EachExit
open Lean Body
structure Row where
  tree : Expr
  values : List Int
  sampleKey : String
  deriving Lean.FromJson

def fixture : World where
  self := .obj 0
  permits k r := k.endsWith ":each:0" && (match r with | .array _ => true | _ => false)
  send _ _ _ _ := none
  standardError _ := none
  rollback _ := none

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let .ok p := Json.parse line >>= (fromJson? (α := Row))
      | throw (IO.userError "invalid row")
    if !p.sampleKey.isEmpty then
      unless Translation.same p.tree (EachExit.sample p.sampleKey) do
        throw (IO.userError "not the proven tree")
    let (o,s) := run fixture 64 p.tree {locals := [("xs",.array (p.values.map V.num))]}
    IO.println (toJson (o,Body.read s.locals "x")).compress
