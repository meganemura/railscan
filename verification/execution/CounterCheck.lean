import Counter
import Translation
open Body Lean
structure Input where
  actual : Expr
  eachKey : String
  addKey : String
  size : Nat
  deriving FromJson

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let .ok i := Json.parse line >>= (fromJson? (α := Input))
      | throw (IO.userError "invalid tree")
    if Translation.same i.actual (Counter.tree i.eachKey i.addKey) then
      let (o,s) := run Counter.world 12 i.actual (Counter.initial (List.replicate i.size .null))
      IO.println (toJson (o,Body.read s.locals "x")).compress
    else IO.println "false"
