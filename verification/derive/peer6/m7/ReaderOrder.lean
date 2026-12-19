import ReaderPhase
open ReaderPhase
namespace ReaderOrder

def forget : Event V → Event Unit
  | .expose => .expose
  | .clear => .clear
  | .write v => .write (v.map fun _ => ())

theorem erased (es : List (Event V)) (nullable absent : Bool) :
    check nullable absent (es.map forget) = check nullable absent es := by
  induction es generalizing absent with
  | nil => rfl
  | cons e es ih =>
    cases e with
    | write v => cases v <;> simp [forget,check,ih]
    | _ => simp [forget,check,ih]

theorem applyPlan {p : V → Prop} {es : List (Event V)}
    (writers : ∀ v, Event.write (some v) ∈ es → p v)
    (aligned : es.map forget = plan)
    (pass : check nullable true plan = true) : safe p nullable none es := by
  rw [← aligned,erased] at pass
  exact sound rfl writers pass

structure Op where
  name : String
  rule : String
  input : String
  omitted : Bool
  deriving Lean.FromJson
structure Field where
  name : String
  type : String
  nullable : Bool
  deriving Lean.FromJson
structure Plan where
  owner : String
  ops : List Op
  fields : List Field
  deriving Lean.FromJson

def output (o : Op) : Option String :=
  match o.rule,o.input,o.omitted with
  | "direct","::String",false => some "::String"
  | "direct","::String",true => some "::String?"
  | "symbol","::Symbol",false => some "::Symbol"
  | "map","::Array[::String]",false
  | "intersection","::Array[::String]?",true => some "::Array[::String]"
  | _,_,_ => none

def project (f : Field) (missing : Bool) (o : Op) : List (Event Unit) :=
  if o.rule == "super" then [.expose]
  else if o.name != f.name then []
  else [.write (if missing && o.omitted && o.rule == "direct" then none else some ())]

def accepts (p : Plan) :=
  let writes := p.ops.filter (·.rule != "super")
  let names := writes.map Op.name
  names.eraseDups.length == names.length && names.length == p.fields.length &&
  (p.fields.map Field.name).eraseDups.length == names.length &&
  p.fields.all fun f =>
    f.nullable == f.type.endsWith "?" &&
    writes.any (fun o => o.name == f.name && output o == some f.type) &&
    [false,true].all fun missing => check f.nullable true (p.ops.flatMap (project f missing))

#print axioms applyPlan
end ReaderOrder
open ReaderOrder

def main (args : List String) : IO Unit := do
  let ps ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List Plan))
  unless ps.length == 4 && ps.all accepts && (ps.flatMap Plan.fields).length == 8 do
    throw (IO.userError "plans")
  let mut failed := 0
  let mut kept := 0
  for p in ps do
    for i in [:p.ops.length+1] do
      let ops := p.ops.take i ++ [⟨"","super","",false⟩] ++ p.ops.drop i
      for f in p.fields do
        let ready := f.nullable || (p.ops.take i).any (·.name == f.name)
        let ok := check f.nullable true (ops.flatMap (project f true))
        if ready != ok then throw (IO.userError "order")
        if ok then kept := kept + 1 else failed := failed + 1
    for o in p.ops do
      if o.rule != "super" then
        if accepts {p with ops := p.ops.filter (·.name != o.name)} then throw (IO.userError "lost")
        let ops := p.ops.map fun x => if x.name == o.name then {x with input := "untyped"} else x
        if accepts {p with ops} then throw (IO.userError "unknown")
  IO.println (ps.length,kept,failed)
