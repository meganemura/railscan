import Lean.Data.Json
namespace RegexpConstant
structure Row where
  key : String
  kind : String
  deriving Lean.FromJson

def check (r : Row) (d : String × String) :=
  r.key == d.1 &&
    ((r.kind == "regular_expression_node" && d.2 == "::Regexp") ||
     (r.kind == "float_node" && d.2 == "::Float") ||
     (r.kind == "frozen_string" && d.2 == "::String"))

-- Stable reads after a single successful literal installation.
inductive After {α : Type} (key : String) (v : α) : (String → Option α) → Prop
  | install {old : String → Option α} : After key v (fun k => if k = key then some v else old k)
  | write : After key v env → other ≠ key →
      After key v (fun k => if k = other then val else env k)

theorem reads {α : Type} {env : String → Option α} {key : String} {v : α} (h : After key v env) :
    env key = some v := by
  induction h with
  | install => simp
  | write _ ne ih => simp [Ne.symm ne,ih]

theorem checked {α : Type} {env : String → Option α} {v x : α} (hasType : String → α → Prop)
    (accepted : check r d = true)
    (regexp : r.kind = "regular_expression_node" → hasType "::Regexp" v)
    (decimal : r.kind = "float_node" → hasType "::Float" v)
    (freeze : r.kind = "frozen_string" → hasType "::String" v)
    (trace : After r.key v env) (read : env d.1 = some x) : hasType d.2 x := by
  simp only [check,Bool.or_eq_true,Bool.and_eq_true,beq_iff_eq] at accepted
  rw [← accepted.1, reads trace] at read
  rw [← Option.some.inj read]
  rcases accepted.2 with ((⟨h, ht⟩ | ⟨h, ht⟩) | ⟨h, ht⟩)
  · rw [ht]; exact regexp h
  · rw [ht]; exact decimal h
  · rw [ht]; exact freeze h
#print axioms checked
end RegexpConstant
def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson?
    (α := List (RegexpConstant.Row × (String × String))))
  IO.println (Lean.toJson (cases.map fun (r,d) => RegexpConstant.check r d)).compress
