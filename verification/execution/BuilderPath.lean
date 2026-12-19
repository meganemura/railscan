import Body
open Lean Body

def emptyFold (enabled : Bool) : World where
  self := .obj 0
  permits k r := enabled && k.contains ":inject:" && r == .array []
  standardError _ := none
  rollback _ := none
  send k r args h :=
    if k.contains ":reverse:" && r == .array [] && args.isEmpty then some (.ok r,h)
    else if k.contains ":fail:" && r == .obj 0 then some (.error (.str "RuntimeError"),h)
    else if k.contains ":inject:" && r == .array [] then
      match args with
      | [_] => if k.startsWith "yield:" then some (.ok (.array []),h) else none
      | [seed,.array []] => if k.startsWith "done:" then some (.ok seed,h) else none
      | _ => none
    else none

def main : IO Unit := do
  let input ← IO.getStdin
  let .ok tree := Json.parse (← input.getLine) >>= (fromJson? (α := Expr))
    | throw (IO.userError "invalid tree")
  for (seed,enabled) in [(V.obj 1,true),(.null,true),(.obj 1,false)] do
    let heap := [("@run",seed),("@use",V.array [])]
    let (o,s) := run (emptyFold enabled) 128 tree {heap}
    IO.println (toJson [toJson o,toJson (s.heap == heap)]).compress
