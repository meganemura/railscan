import DefinedField
import Translation
open Body Lean

def fixture (mode : String) : World where
  self := .obj 1
  send k r args h :=
    if k.endsWith ":compute:0" && r == .obj 1 && args.isEmpty then
      let values := match h.lookup "count" with
        | some (.num n) => n
        | _ => 0
      let post := write h "count" (.num (values+1))
      match mode with
      | "raise" => some (.error (.str "raised"),post)
      | "nil" => some (.ok .null,post)
      | "false" => some (.ok (.bool false),post)
      | "zero" => some (.ok (.num 0),post)
      | _ => none
    else none
  permits _ _ := false
  standardError _ := none
  rollback _ := none

def matchesCache (tree : Expr) : Bool :=
  match tree with
  | .node _ _ [.node _ _ [.node _ key _,_,.node _ _ [.node _ _ [rhs]]],_] =>
    Translation.same tree (DefinedField.cache key rhs)
  | _ => false

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let .ok ir := Json.parse line >>= (fromJson? (α := Expr))
      | throw (IO.userError "invalid tree")
    IO.println (matchesCache ir)
    for mode in ["nil","false","zero","raise"] do
      let w := fixture mode
      let (a,s) := run w 64 ir {}
      let (b,t) := run w 64 ir s
      IO.println (toJson [toJson a,toJson b,toJson (t.heap.lookup "@memo").isSome,
        toJson (Body.read t.heap "count")]).compress
