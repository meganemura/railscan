import Reach
open Lean Reach
def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let .ok e := Json.parse line >>= (fromJson? (α := Evidence))
      | throw (IO.userError "invalid evidence")
    IO.println (toJson (accept e)).compress
