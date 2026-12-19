import Cleanup
open Lean Body

def world (fail : Bool) : World where
  self := .obj 1
  permits k r := k.endsWith ":raise:0" && r == .obj 1
  standardError := fun _ => none
  rollback := fun _ => none
  send k r args h :=
    if (k.endsWith ":close:0" || k.endsWith ":close:1") && r == .obj 1 && args.isEmpty then
      some ((if fail then .error (.str "cleanup") else .ok .null),write h "closed" (.bool true))
    else none

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let .ok tree := Json.parse line >>= (fromJson? (α := Expr))
      | throw (IO.userError "bad input")
    for fail in [false,true] do
      let (exit,s) := (eval (world fail) 32 tree).run {}
      let label := match exit with
        | .error (.brk (.num 7)) => "break"
        | .error (.raised (.str msg)) => msg
        | _ => "unmatched"
      IO.println (toJson (label,read s.heap "closed")).compress
