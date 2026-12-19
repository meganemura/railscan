import Body
open Lean Body

-- A finite conversion/compilation contract. Successful regex objects
-- are observed through their source. No matching engine is assumed.
def world (enabled : Bool) : World where
  self := .obj 1
  permits _ _ := false
  standardError _ := none
  rollback _ := none
  send k r args h :=
    if k.contains ":to_s:" && r == .num 2 && args.isEmpty then some (.ok (.str "2"),h)
    else if k.contains ":regexp:" && enabled && r == .obj 1 then
      match args with
      | [.str s] =>
        if s == "\\A[\\z" then some (.error (.str "RegexpError"),h)
        else if ["\\Ax\\z","\\A2\\z","\\A\\d\\z"].contains s then some (.ok (.obj 2),write h "pattern" (.str s))
        else none
      | _ => none
    else if k.contains ":source:" && r == .obj 2 && args.isEmpty then
      (h.lookup "pattern").map fun v => (.ok v,h)
    else none

def main : IO Unit := do
  let line ← (← IO.getStdin).getLine
  let .ok e := Json.parse line >>= (fromJson? (α := Expr))
    | throw (IO.userError "bad tree")
  for enabled in [true,false] do
    for v in [V.str "x", .num 2, .str "\\d", .str "["] do
      let (o,s) := run (world enabled) 64 e {locals := [("input",v)]}
      IO.println (toJson (o,Body.read s.locals "seen")).compress
