import Body
open Body Lean
namespace Fixture

def selector (key : String) := ((key.splitOn ":").reverse[1]?).getD ""

def send (key : String) (r : V) (args : List V) (h : Body.Map) : Option (Except V V × Body.Map) := do
  if key.startsWith "yield:" && selector key == "collect" then return (.ok r,h)
  if key.startsWith "done:" && selector key == "collect" then return (.ok (← args.getLast?),h)
  match selector key,args with
  | "super_node", [x] | "yield_node", [x] => return (.ok x,h)
  | "forwarding_super_node", [] => return (.ok (read h "#arg"),h)
  | "literal", [x] => return (.ok x,h)
  | "..", [.num 1,.num 3] => return (.ok (.str "1..3"),h)
  | "regular_expression_node", [.str "/hello/i"] => return (.ok (.str "/hello/i"),h)
  | "float_node", [.str "1.25"] => return (.ok (.str "1.25"),h)
  | "raise", [.str s] => return (.error (.str s),h)
  | _,_ => pure ()
  if selector key == "rollback!" && r == .obj 0 && args.isEmpty then return (.error (.sym "rollback"),h)
  match selector key,r,args with
  | "record=", .obj 0, [x] | "[]=", .obj 0, [_,x] => return (.ok (.bool false),write h "@record" x)
  | _,_,_ => pure ()
  let v ← match selector key,r,args with
    | "identity", .obj 0, [x] => some x
    | "record", .obj 0, [] => some (read h "@record")
    | "Record", .obj 0, [] => some (.num 7)
    | "===", a, [b] => some (.bool (a == b))
    | "nil?", a, [] => some (.bool (a == .null))
    | "to_s", .num n, [] => some (.str (toString n))
    | "to_s", .bool b, [] => some (.str (toString b))
    | "to_s", .null, [] => some (.str "")
    | "to_s", .sym s, [] => some (.str s)
    | "pick", .obj 0, [.hash true [.sym "x",x]] => some x
    | _,_,_ => none
  return (.ok v,h)

def fixture : World := ⟨.obj 0,send,fun k _ => ["each","transaction","raise","map","filter","select","reject","tap","then","any?","find","collect"].contains (selector k),
  fun _ => some true,fun v => some (v == .sym "rollback")⟩

def casesFor (t : Body.Expr) : Json :=
  toJson ([V.null,.bool false,.bool true,.num 0,.str "",.num 7].map fun x =>
    let (o,s) := Body.run fixture 128 t {locals := [("x",x)], heap := [("#arg",x)]}
    (o,s.heap.lookup "@record"))

end Fixture

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let l ← input.getLine
    if l.isEmpty then break
    let e ← IO.ofExcept (Json.parse l >>= fromJson? (α := Body.Expr))
    IO.println (Fixture.casesFor e).compress
