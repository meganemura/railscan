import Body
import SingleYield
import Translation
open Lean Body
structure Probe where
  tree : Expr
  keys : Array String
  deriving Lean.FromJson

def streamWorld (keys : Array String) (rows : List V) (escape : Bool) : World where
  self := .obj 1
  permits k r := (k == keys[0]! && r == .obj 1) || (k == keys[3]! && r == .obj 3)
  standardError := fun _ => none
  rollback := fun _ => none
  send k r args h := Id.run do
    let answer := fun v => some (Except.ok v,h)
    if k == "yield:" ++ keys[0]! && r == .obj 1 && args == [.str "query"] then
      return answer (.array [.obj 2])
    if k == keys[1]! && r == .obj 2 && args == [.array []] then return answer (.array [])
    if k == keys[2]! && r == .obj 1 && args == [.obj 2] then return answer (.obj 3)
    if k == keys[5]! && r == .obj 3 && args.isEmpty then return answer (.array rows)
    if k == keys[6]! && r == .array rows && args.isEmpty then
      return some (.ok r,write h "frozen" (.bool true))
    if k == "yield:" ++ keys[3]! && r == .obj 3 && args.isEmpty then return answer (.array rows)
    if k == keys[4]! && r == .obj 1 && !escape then
      if let [row] := args then return some (.ok (.bool true),("row",row) :: h)
    if k == "done:" ++ keys[3]! && r == .obj 3 &&
        args == [.array (rows.map fun _ => .bool true)] then return answer r
    if k == "done:" ++ keys[0]! && r == .obj 1 then
      if let [.str "query",.array [v]] := args then
        return some (.ok v,write h "closed" (.bool true))
    return none

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let .ok p := Json.parse line >>= (fromJson? (α := Probe))
      | throw (IO.userError "bad input")
    unless p.keys.size == 7 do throw (IO.userError "wrong sites")
    let .node _ _ [.node _ _ [_,_,body,_]] := p.tree | throw (IO.userError "wrong body")
    let expected := Expr.node "seq" "" [SingleYield.outer "stmt" p.keys[0]! "sql" body]
    unless Translation.same p.tree expected do throw (IO.userError "wrong prefix")
    for count in [0,1,2] do
      let rows := (List.range count).map fun i => V.array [.num (Int.ofNat i)]
      for mode in ["array","each","escape"] do
        let w := streamWorld p.keys rows (mode == "escape")
        let block := if mode == "array" then V.null else V.obj 4
        let (o,s) := run w 64 p.tree {locals := [("block",block),("sql",.str "query"),("bind_vars",.array [])]}
        let seen := (s.heap.filterMap fun (k,v) => if k == "row" then some v else none).reverse
        IO.println (toJson (o,seen,read s.heap "closed",read s.heap "frozen")).compress
