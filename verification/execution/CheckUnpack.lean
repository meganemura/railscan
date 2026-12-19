import Body
open Body Lean

def fixture (mode : String) : World where
  self := .obj 0
  permits _ _ := mode != "denied"
  standardError _ := none
  rollback _ := none
  send k r args h :=
    if k.endsWith ":produce:0" && r == .obj 0 && args.isEmpty && h.lookup "@made" == none then
      let v := match mode with
        | "empty" => V.array []
        | "short" => .array [.num 1]
        | "long" => .array [.num 1,.num 2,.num 3]
        | "scalar" => .num 7
        | _ => .obj 1
      some (.ok v,write h "@made" (.num 1))
    else if k.endsWith ":unpack.to_ary:1" && args.isEmpty then
      if r == .num 7 then some (.ok .null,h)
      else if r == .obj 1 then
        let post := write h "@converted" (.bool true)
        match mode with
        | "convert" | "denied" => some (.ok (.array [.num 4,.num 5]),post)
        | "decline" => some (.ok .null,post)
        | "raise" => some (.error (.str "RuntimeError"),post)
        | "wrong" => some (.error (.str "TypeError"),post)
        | _ => none
      else none
    else none

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let .ok e := Json.parse line >>= (fromJson? (α := Expr))
      | throw (IO.userError "bad tree")
    for mode in ["empty","short","long","scalar","convert","decline","raise","wrong","missing","denied"] do
      let (o,s) := run (fixture mode) 64 e {locals := [("a",.num 9)],heap := [("@b",.num 8)]}
      IO.println (toJson [toJson o,toJson (Body.read s.locals "a"),toJson (Body.read s.heap "@b"),
        toJson (Body.read s.heap "@made"),toJson (Body.read s.heap "@converted")]).compress
