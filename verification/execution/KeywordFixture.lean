import Body
open Lean Body

def entries : List V := [.sym "b",.num 6,.sym "a",.num 7,.str "a",.num 8]
def fixture : World where
  self := .obj 0
  permits _ _ := false
  standardError _ := none
  rollback _ := none
  send k r args h :=
    if k.contains ":double.to_hash:" && args.isEmpty then
      let post := write h "@converted" (Body.read h "@step")
      match r with
      | .obj 1 => some (.ok (.hash false entries),post)
      | .obj 2 => some (.error (.str "TypeError"),post)
      | .obj 3 => some (.error (.str "RuntimeError"),post)
      | _ => none
    else if k.contains ":sink:" && r == .obj 0 then
      match args with
      | [.hash true xs] => some (.ok (.hash false xs),h)
      | _ => none
    else none

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let .ok tree := Json.parse line >>= (fromJson? (α := Expr))
      | throw (IO.userError "invalid tree")
    for v in [V.null,.hash false [],.hash false entries,.obj 1,.obj 2,.obj 3,.obj 4,.hash false [.num 0,.num 1]] do
      let (o,s) := run fixture 64 tree {locals := [("h",v)]}
      IO.println (toJson [toJson o,toJson (Body.read s.heap "@step"),toJson (Body.read s.heap "@converted")]).compress
