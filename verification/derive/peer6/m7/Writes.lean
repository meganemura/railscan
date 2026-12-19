import Body
open Body
namespace Writes
inductive Form where
  | empty
  | flag (field : String)
  | title (field text : String)
  deriving Lean.FromJson

def ir : Form → Expr
  | .empty => .node "nil" "" []
  | .flag f => .node "seq" "" [.node "put" f [.node "true" "" []]]
  | .title f t => .node "seq" "" [.node "put" f [.node "str" t []]]

def value : Form → V
  | .empty => .null
  | .flag _ => .bool true
  | .title _ t => .str t

def after (s : State) : Form → State
  | .empty => s
  | .flag f => {s with heap := write s.heap f (.bool true)}
  | .title f t => {s with heap := write s.heap f (.str t)}

theorem exactRun (c : Form) (run : Allows w fuel (ir c) s (.normal v) post) :
    v = value c ∧ post = after s c := by
  have eq : Body.run w fuel (ir c) s = (.unknown,s) ∨
      Body.run w fuel (ir c) s = (.normal (value c),after s c) := by
    cases c <;> (match fuel with
      | 0 | 1 | 2 | _+3 => first | exact Or.inl rfl | exact Or.inr rfl)
  have h := run.1
  rcases eq with e | e <;> rw [e] at h <;> cases h
  exact ⟨rfl,rfl⟩
#print axioms exactRun

def parse : Expr → Option Form
  | .node "nil" "" [] => some .empty
  | .node "seq" "" [.node "put" f [.node "true" "" []]] => some (.flag f)
  | .node "seq" "" [.node "put" f [.node "str" t []]] => some (.title f t)
  | _ => none

def typeOf : Form → String
  | .empty => "nil"
  | .flag _ => "bool"
  | .title _ _ => "::String"

def fits (ty : String) (v : V) :=
  (ty = "nil" ∧ v = .null) ∨ (ty = "bool" ∧ ∃ b, v = .bool b) ∨
  (ty = "::String" ∧ ∃ t, v = .str t)

theorem bound (shape : parse e = some c) (typed : ty = typeOf c)
    (run : Allows w fuel e s (.normal v) post) :
    fits ty v ∧ post = after s c := by
  have eq : e = ir c := by
    unfold parse at shape
    split at shape <;> cases shape <;> rfl
  rw [eq] at run
  obtain ⟨rfl,h⟩ := exactRun c run
  refine ⟨?_,h⟩
  subst ty
  cases c <;> simp [fits,value,typeOf]
#print axioms bound

structure Row where
  line : Nat
  expr : Expr
  ty : String
  deriving Lean.FromJson
end Writes

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Writes.Row))
  unless rows.map (·.line) == [20,352,354,479,577,844,849,877,927] do
    throw (IO.userError "inventory mismatch")
  for r in rows do
    unless (Writes.parse r.expr).map Writes.typeOf == some r.ty do
      throw (IO.userError "shape or type mismatch")
  IO.println "9 normal return and state checks"
