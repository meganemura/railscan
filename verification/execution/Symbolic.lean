import Body
open Body Lean

structure Request where
  tree : Body.Expr
  inputs : List String
  fields : List String
  deriving FromJson

def probe (x : V) (req : Request) : Json :=
  let w : World := {
    self := .obj 0
    permits := fun _ _ => true
    standardError := fun _ => some true
    rollback := fun _ => some false
    send := fun key _ _ heap =>
      let sel := ((key.splitOn ":").reverse[1]?).getD ""
      let result := if key.startsWith "yield:" then Except.ok (V.array [x])
        else if sel == "unpack.to_ary" then Except.ok .null
        else if sel == "double.to_hash" then Except.error (.str "TypeError")
        else if sel == "raise" then Except.error (.str "raised")
        else if sel == "to_s" then Except.ok (.str "symbolic")
        else Except.ok (.array [x])
      some (result,heap) }
  let (out,s) := Body.run w 128 req.tree {locals := req.inputs.map (·, x), heap := if x == .array [.num 0] then req.fields.map (·, x) else []}
  toJson (out,s.heap)

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let l ← input.getLine
    if l.isEmpty then break
    let req ← IO.ofExcept (Json.parse l >>= fromJson? (α := Request))
    IO.println (toJson ([V.null,.bool false,.num 0,.array [.num 0]].map (probe · req))).compress
