import Lean.Data.Json
namespace WriterCalls

inductive Mode where
| assignment | send
def result {V : Type} (m : Mode) (rhs body : V) : V :=
  match m with
  | .assignment => rhs
  | .send => body

structure Plan where
  inputs : List String
  outputs : List String
deriving Lean.FromJson

def infer (m : Mode) (p : Plan) := result m p.inputs p.outputs

-- Nested assignment in the method body returns its own RHS. The outer
-- invocation of the same method observes it only for an ordinary send.
theorem nested {V : Type} {fits : V → String → Prop} {x y internal : V} {p : Plan}
    (input : ∃ t ∈ p.inputs, fits x t) (body : ∃ t ∈ p.outputs, fits y t)
    (m : Mode) :
    ∃ t ∈ infer m p, fits (result m x (result .assignment y internal)) t := by
  cases m
  · exact input
  · exact body

example : result .assignment "news" "Category" ≠ result .send "news" "Category" := by decide
end WriterCalls
#print axioms WriterCalls.nested
open WriterCalls
def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let .ok plans := Lean.Json.parse data >>= Lean.fromJson? (α := List Plan)
    | throw (IO.userError "bad writer")
  IO.println (Lean.toJson (plans.map fun p => (infer .assignment p, infer .send p))).compress
