import Body
open Lean Body

def fixture (row : V) : World where
  self := .obj 0
  permits _ _ := true
  standardError _ := some true
  rollback _ := none
  send k r args h :=
    if k.startsWith "yield:" && k.endsWith ":feed:0" && args.isEmpty then
      some (.ok (.array [row]), h)
    else if k.startsWith "done:" && k.endsWith ":feed:0" then
      match args with
      | [.array [v]] => some (.ok v,write h "@finished" (.bool true))
      | _ => none
    else if k.endsWith ":unpack.to_ary:1" then
      match r with
      | .num _ => some (.ok .null,h)
      | .obj 1 => some (.ok (.array [.num 6,.num 7]),h)
      | .obj 2 => some (.error (.str "conversion"),h)
      | _ => none
    else none

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let .ok tree := Json.parse line >>= (fromJson? (α := Expr))
      | throw (IO.userError "invalid tree")
    for row in [V.array [], .num 1,.array [.num 2],.array [.num 3,.num 4,.num 5],.obj 1,.obj 2] do
      let (o,s) := run (fixture row) 64 tree {locals := [("a",.num 9),("b",.num 8)]}
      IO.println (toJson [toJson o,toJson (Body.read s.locals "a"),toJson (Body.read s.locals "b"),
        toJson (Body.read s.locals "seen"),toJson (Body.read s.heap "@finished")]).compress
