import Translation
open Lean Translation Body

def fixture : World where
  self := .obj 1
  send k r args h :=
    if r == .obj 1 && args.isEmpty then
      if k.contains ":touch:" then some (.ok (.bool true),write h "@seen" (.bool true))
      else if k.contains ":boom:" then some (.error (.str "RuntimeError"),write h "@seen" (.bool true))
      else none
    else none
  permits := fun _ _ => false
  standardError := fun _ => none
  rollback := fun _ => none

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let .ok row := Json.parse line >>= (fromJson? (α := Input))
      | throw (IO.userError "invalid witness")
    unless full row.src row.ir do throw (IO.userError "invalid IR")
    for v in [V.null,V.bool false,V.bool true,V.obj 1] do
      let (o,s) := observe fixture 64 row.src {locals := [("x",v)], heap := [("@a",v)]}
      IO.println (toJson (o,read s.heap "@seen")).compress
