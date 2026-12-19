import Translation
open Lean Translation

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    match Json.parse line >>= (fromJson? (α := Input)) with
    | .ok row => IO.println (full row.src row.ir)
    | .error _ => throw (IO.userError "invalid witness")
