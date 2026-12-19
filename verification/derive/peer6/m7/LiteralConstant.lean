import Body
open Body
namespace LiteralConstant
def names : V → Option String
  | .str _ => some "::String"
  | .sym _ => some "::Symbol"
  | .num _ => some "::Integer"
  | .bool _ => some "bool"
  | .null => some "nil"
  | _ => none

def matchesType (name : String) (v : V) : Prop :=
  (name = "::String" ∧ ∃ s, v = .str s) ∨
  (name = "::Symbol" ∧ ∃ s, v = .sym s) ∨
  (name = "::Integer" ∧ ∃ i, v = .num i) ∨
  (name = "bool" ∧ ∃ b, v = .bool b) ∨
  (name = "nil" ∧ v = .null)

theorem valid (eq : names v = some ty) : matchesType ty v := by
  cases v <;> simp [names] at eq <;> subst ty <;> simp [matchesType]

structure Row where
  key : String
  kind : String
  deriving Lean.FromJson

def sample : String → Option V
  | "string_node" => some (.str "")
  | "integer_node" => some (.num 0)
  | "symbol_node" => some (.sym "")
  | "true_node" => some (.bool true)
  | "false_node" => some (.bool false)
  | "nil_node" => some .null
  | _ => none

def check (r : Row) (decoded : String × String) :=
  r.key == decoded.1 && ((sample r.kind).bind names == some decoded.2)

def represents (kind : String) (v : V) : Prop :=
  match v with
  | .str _ => kind = "string_node"
  | .num _ => kind = "integer_node"
  | .sym _ => kind = "symbol_node"
  | .bool true => kind = "true_node"
  | .bool false => kind = "false_node"
  | .null => kind = "nil_node"
  | _ => False

theorem same (h : represents kind v) : names v = (sample kind).bind names := by
  cases v with
  | bool b => cases b <;> simp [represents] at h <;> subst kind <;> rfl
  | _ => simp [represents] at h <;> subst kind <;> rfl

theorem checked (ok : check r decoded = true)
    (literal : represents r.kind v) :
    r.key = decoded.1 ∧ matchesType decoded.2 v := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
  exact ⟨ok.1,valid ((same literal).trans ok.2)⟩
#print axioms checked
end LiteralConstant

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson?
    (α := List (LiteralConstant.Row × (String × String))))
  IO.println (Lean.toJson (cases.map fun (r,d) => LiteralConstant.check r d)).compress
