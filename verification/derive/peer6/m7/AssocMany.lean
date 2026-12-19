import Lean
namespace AssocMany
structure Fact where
  owner : String
  target : String
  name : String
  names : List String
  key : String
  binding : String
  deriving Lean.FromJson

inductive Result where
  | proxy (target : String)
  | ids (values : List (Option Int))
  | records (items : List String)
  | rollback
  | unexpected

inductive Method where
  | read | write | ids | writeIds
  deriving DecidableEq

structure Proof where
  idsClean : Bool
  recordsClean : Bool

inductive Run (target : String) (p : Proof) : Method → Result → Prop
  | read : Run target p .read (.proxy target)
  | pluck : Run target p .ids (.ids vs)
  | poisoned : p.idsClean = false → Run target p .ids .unexpected
  | replaced (kind : m = .write ∨ m = .writeIds) (typed : ∀ x ∈ xs, x = target) :
      Run target p m (.records xs)
  | abort (kind : m = .write ∨ m = .writeIds) : Run target p m .rollback
  | damaged (kind : m = .write ∨ m = .writeIds) (bad : p.recordsClean = false) :
      Run target p m .unexpected

def enabled (p : Proof) : Method → Bool
  | .read => true
  | .ids => p.idsClean
  | _ => p.recordsClean

def valid (target : String) : Method → Result → Prop
  | .read, .proxy c => c = target
  | .ids, .ids _ => True
  | .write, .rollback | .writeIds, .rollback => True
  | .write, .records xs | .writeIds, .records xs => ∀ x ∈ xs, x = target
  | _, _ => False

theorem criterion (p : Proof) (target : String) (m : Method) :
    enabled p m = true ↔ ∀ v, Run target p m v → valid target m v := by
  constructor
  · intro h v r
    cases r <;> simp_all [enabled,valid] <;> grind [enabled,valid]
  · intro h
    cases m with
    | read => rfl
    | ids =>
      cases e : p.idsClean
      · exact False.elim (h _ (.poisoned e))
      · exact e
    | write =>
      cases e : p.recordsClean
      · exact False.elim (h _ (.damaged (.inl rfl) e))
      · exact e
    | writeIds =>
      cases e : p.recordsClean
      · exact False.elim (h _ (.damaged (.inr rfl) e))
      · exact e

def sig (t : String) : Method → String
  | .read => "() -> ::ActiveRecord::Associations::CollectionProxy"
  | .ids => "() -> ::Array[::Integer?]"
  | .write => s!"(::Array[::{t}]) -> ::Array[::{t}]?"
  | .writeIds => s!"(::Array[::Integer]) -> ::Array[::{t}]?"

def emit (p : Proof) (f : Fact) : Option String := do
  guard (f.binding == f.owner ++ "::GeneratedAssociationMethods" && !f.key.isEmpty)
  let [get,set,ids,setIds] := f.names | none
  guard (get == f.name && set == get ++ "=" && ids.endsWith "_ids" && setIds == ids ++ "=")
  let methods : List Method := [.read,.write,.ids,.writeIds]
  let rows := (f.names.zip methods).filterMap fun (n,m) =>
    if enabled p m then some s!"  def {n}: {sig f.target m}\n" else none
  return s!"class ::{f.owner}\n" ++ String.join rows ++ "end\n"

#print axioms criterion
end AssocMany
open AssocMany
namespace ExtraProxy
structure Entry where
  owner : String
  name : String
  binding : String
  deriving Lean.FromJson
def emit (e : Entry) :=
  if e.binding == e.owner ++ "::GeneratedAssociationMethods" then
    some s!"class ::{e.owner}\n  def {e.name}: {sig "" .read}\nend\n"
  else none

theorem uniform (r : Run target p .read v) :
    (∀ other, sig other .read = sig target .read) ∧ valid target .read v :=
  ⟨fun _ => rfl,(criterion p target .read).mp rfl v r⟩
#print axioms uniform
end ExtraProxy

def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let fs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "many.json")) >>= Lean.fromJson? (α := List Fact))
  for ids in [true,false] do
    for records in [true,false] do
      let some rows := fs.mapM (emit ⟨ids,records⟩) | throw (IO.userError "binding")
      IO.FS.writeFile (dir ++ s!"many-{ids}-{records}.rbs") (String.join rows)

  let residual ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "many_proxy.json")) >>= Lean.fromJson? (α := List ExtraProxy.Entry))
  let some proxies := residual.mapM ExtraProxy.emit | throw (IO.userError "proxy")
  IO.FS.writeFile (dir ++ "many_proxy.rbs") (String.join proxies)
