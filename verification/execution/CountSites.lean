import Body
import CountLocal
import Translation
open Body Lean
structure Input where
  tree : Expr
  localName : String
  direct : Bool
  n : Nat
  misses : Nat
  failAt : Nat
  missing : Bool
  late : Bool
  deriving FromJson

def fixture (i : Input) : World where
  self := .obj 0
  permits _ _ := true
  standardError _ := none
  rollback _ := none
  send k r args h := do
    let site ← (k.splitOn ":").getLast? >>= String.toNat?
    let answer := fun (v : V) => some (Except.ok v,h)
    let action := fun (_ : Unit) =>
      if i.missing && i.failAt == h.length+1 then none else
      if i.failAt == h.length+1 then some (Except.error (V.str "stop"),if i.late then ("effect",V.null)::h else h)
      else some (Except.ok (V.num 1),("effect",V.null)::h)
    match i.direct,site,r,args with
    | true,0,_,_ | true,3,_,_ | true,10,_,_ | true,14,_,_ => answer (.obj 1)
    | true,2,_,_ | true,13,_,_ => answer (.str "base")
    | true,1,_,_ => answer (.array (List.replicate i.misses (.str "other") ++ List.replicate i.n (.str "a-1.png")))
    | true,8,_,_ => answer (.str "a")
    | true,6,_,_ => answer (.obj 2)
    | true,5,.str "a-1.png",[.obj 2] => answer (.obj 3)
    | true,5,.str "other",[.obj 2] => answer .null
    | true,11,_,[.str "base/a-1.png"] => action ()
    | true,15,.num v,[.num 1] | false,20,.num v,[.num 1] => answer (.num (v+1))
    | false,0,_,_ => answer (.obj 1)
    | false,1,_,_ =>
      if k.startsWith "yield:" then
        answer (.array ((List.range i.n).map fun j => .array [.str ("delete_" ++ toString j),.str "1"]))
      else if k.startsWith "done:" then answer r else none
    | false,3,.str s,[] => answer (.str s)
    | false,4,.str "1",[.str "1"] => answer (.bool true)
    | false,5,_,_ | false,6,_,_ | false,7,_,_ | false,8,_,_
    | false,10,_,_ | false,21,_,_ => answer (.obj 2)
    | false,9,.obj 2,_ => answer (.str "a")
    | false,11,_,_ | false,13,_,_ | false,17,_,_ => answer (.num 1)
    | false,15,_,_ => answer (.num 2)
    | false,12,.num a,[.num b] | false,16,.num a,[.num b] => answer (.bool (a == b))
    | false,14,_,_ | false,22,_,_ => answer (.bool true)
    | false,19,_,_ => action ()
    | false,23,.num v,[] => answer (.str (toString v))
    | false,24,.str s,[.num _] => answer (.str s)
    | false,25,_,_ => answer (.str "tail")
    | _,_,_,_ => none

-- These are shape obligations. The selector and per-yield contracts
-- remain separate inputs of localCount.
def localRow (key : String) (tree : Expr) : Bool :=
  match tree with
  | .node "seq" "" [_,.node "each" e [src,.node "bind" name [],
      .node "seq" "" [action,.node "let" k [.node "call" add _]]],_] =>
    let body := Expr.node "seq" "" [action,.node "let" key [.node "call" add
      [.node "get" key [],.node "int" "1" []]]]
    k == key && name != key && add.contains ":+:" && e.contains ":each:" &&
      Translation.same tree (CountTail.localTree key e name src body)
  | _ => false

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let .ok i := Json.parse line >>= (fromJson? (α := Input))
      | throw (IO.userError "invalid input")
    unless localRow i.localName i.tree == i.direct do
      throw (IO.userError "wrong certificate class")
    let (o,s) := run (fixture i) 100 i.tree {heap := []}
    IO.println (toJson (o,Body.read s.locals i.localName,s.heap.length)).compress
