import Body
open Lean Body

def fixture (allow : Bool) : World where
  self := .obj 0
  permits k _ := k.contains ":raise:"
  standardError _ := some true
  rollback _ := none
  send k r args h :=
    if k.contains ":rescue.===:" then
      if !allow then none else
      match r,args with
      | .str name,[.str _] =>
        let post := ("tested",V.str name) :: h
        match name with
        | "Miss" => some (.ok (.bool false),post)
        | "Hit" => some (.ok (.bool true),post)
        | "Crash" => some (.error (.str "match failed"),post)
        | _ => none
      | _,_ => none
    else if r == .obj 0 && args.isEmpty then
      if k.contains ":Miss:" then some (.ok (.str "Miss"),h)
      else if k.contains ":Hit:" then some (.ok (.str "Hit"),h)
      else if k.contains ":Crash:" then some (.ok (.str "Crash"),h)
      else if k.contains ":message:" then none
      else none
    else if k.contains ":message:" && args.isEmpty then some (.ok r,h)
    else none

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let .ok e := Json.parse line >>= (fromJson? (α := Expr))
      | throw (IO.userError "bad tree")
    for allow in [true,false] do
      let (o,s) := run (fixture allow) 64 e {}
      let tested := (s.heap.filterMap fun (k,v) => if k == "tested" then some v else none).reverse
      IO.println (toJson [toJson o,toJson tested,toJson (Body.read s.heap "@done"),
        toJson (Body.read s.locals "error")]).compress
