import Body
open Body
namespace Scoped

-- Admission is external to the IR. A name alone never authorizes Rails semantics.
structure Plan where
  key : String
  receiver : Expr
  names : List String
  body : Expr

def select (admit : String → Bool) : Expr → Option Plan
  | .node "seq" "" [.node "sendBlock" k [r,.node "bind" "" slots,b]] => do
    guard (admit k && (k.splitOn ":").reverse[1]? == some "transaction")
    match r with
    | .node "self" "" [] | .node "constant" _ [] => pure ()
    | _ => none
    let names ← slots.mapM fun slot => do
      let .node "slot" n [] := slot | none
      guard (!n.isEmpty)
      return n
    guard (!names.isEmpty && names.eraseDups == names)
    return ⟨k,r,names,b⟩
  | _ => none

def hide (ns : List String) (s : State) :=
  {s with locals := s.locals.filter fun p => !ns.contains p.1}

def restore (ns : List String) (s t : State) :=
  {t with locals := (s.locals.filter fun (p : String × V) => ns.contains p.1) ++ (hide ns t).locals}

def dedicated (p : Plan) : Expr :=
  .node "seq" "" [.node "transaction" p.key [p.receiver,.node "bind" "" [],p.body]]

def execute (w : World) (n : Nat) (p : Plan) (s : State) :=
  let (o,t) := Body.run w n (dedicated p) (hide p.names s)
  (o,restore p.names s t)

def run (admit : String → Bool) (w : World) (n : Nat) (e : Expr) (s : State) :=
  match select admit e with
  | none => (Outcome.unknown,s)
  | some p => execute w n p s

theorem refused (w n e s) : run (fun _ => false) w n e s = (.unknown,s) := by
  have h : select (fun _ => false) e = none := by
    unfold select
    split <;> rfl
  rw [run,h]

theorem frame (ns s t) :
    (restore ns s t).heap = t.heap ∧
    (restore ns s t).locals.filter (fun (p : String × V) => ns.contains p.1) =
      s.locals.filter (fun (p : String × V) => ns.contains p.1) ∧
    (hide ns (restore ns s t)).locals = (hide ns t).locals := by
  simp [restore,hide,List.filter_filter]

theorem normal (h : run admit w n e s = (.normal v,t)) :
    ∃ p u, select admit e = some p ∧
      Allows w n (dedicated p) (hide p.names s) (.normal v) u ∧
      t = restore p.names s u := by
  unfold run at h
  split at h
  · cases h
  · rename_i p ok
    unfold execute at h
    cases eq : Body.run w n (dedicated p) (hide p.names s) with
    | mk out u =>
      rw [eq] at h
      cases h
      exact ⟨p,u,ok,⟨eq,by simp⟩,rfl⟩

def fixture : World where
  self := .obj 0
  permits := fun _ _ => true
  standardError := fun _ => some true
  rollback := fun x => some (x == .sym "rollback")
  send k _ _ h :=
    if (k.splitOn ":").reverse[1]? == some "rollback!" then some (.error (.sym "rollback"),h)
    else none

#print axioms normal
#print axioms frame
#print axioms refused
end Scoped

def main : IO Unit := do
  let stdin ← IO.getStdin
  repeat
    let line ← stdin.getLine
    if line.isEmpty then break
    let e ← IO.ofExcept (Lean.Json.parse line >>= Lean.fromJson? (α := Body.Expr))
    let some p := Scoped.select (fun _ => true) e | IO.println "null"; continue
    let init : State := {locals := [("x",.num 3)]}
    let (o,s) := Scoped.execute Scoped.fixture 128 p init
    IO.println (Lean.toJson (p.names,o,s.heap,s.locals)).compress
