import ViewLiteralCore
open ViewLiteral
namespace LoadedView

-- An abstract MRI fragment with a resolved forward target.
inductive Code where
  | pushText | pushNumber | pushTrue | pushFalse | pushNil
  | readFlag | jumpUnless | target | leave
  deriving Lean.FromJson, DecidableEq

def literal : Code → Option Expr
  | .pushText => some .text
  | .pushNumber => some .number
  | .pushTrue => some .yes
  | .pushFalse => some .no
  | .pushNil => some .absent
  | _ => none

def decode : List Code → Option Expr
  | [x,.leave] => literal x
  | [.readFlag,.jumpUnless,x,.leave,.target,y,.leave] => do
    return .branch (← literal x) (← literal y)
  | _ => none

inductive Push : Code → Value → Prop where
  | text : Push .pushText (.text s)
  | number : Push .pushNumber (.number n)
  | yes : Push .pushTrue (.flag true)
  | no : Push .pushFalse (.flag false)
  | absent : Push .pushNil .absent

inductive Run : List Code → Bool → Value → Prop where
  | straight : Push x v → Run [x,.leave] b v
  | fall : Push x v → Run [.readFlag,.jumpUnless,x,.leave,.target,y,.leave] true v
  | jump : Push y v → Run [.readFlag,.jumpUnless,x,.leave,.target,y,.leave] false v

theorem pushed (h : Push x v) : ∃ t, literal x = some t ∧ Returns t v := by
  cases h <;> first | exact ⟨_,rfl,.text⟩ | exact ⟨_,rfl,.number⟩ |
    exact ⟨_,rfl,.yes⟩ | exact ⟨_,rfl,.no⟩ | exact ⟨_,rfl,.absent⟩

theorem simulation (ok : decode code = some t) (run : Run code flag v) :
    Returns t v := by
  cases run with
  | straight h =>
    obtain ⟨a,ha,r⟩ := pushed h
    simp [decode,ha] at ok
    exact ok ▸ r
  | @fall x _ y h =>
    obtain ⟨a,ha,r⟩ := pushed h
    cases hy : literal y <;> simp [decode,ha,hy] at ok
    subst t
    exact .left r
  | @jump y _ x h =>
    obtain ⟨a,ha,r⟩ := pushed h
    cases hx : literal x <;> simp [decode,ha,hx] at ok
    subst t
    exact .right r

#print axioms simulation
end LoadedView

namespace LoadedView
def agrees (code : List Code) (p : Plan) : Bool :=
  match decode code with
  | none => false
  | some body => infer body == infer p.body

theorem issued (read : decoded = emit pool p) (active : decoded ≠ [])
    (ok : agrees code p = true) (run : Run code flag v) : tag v ∈ decoded := by
  unfold agrees at ok
  split at ok
  · contradiction
  next body dec =>
    have member := sound (simulation dec run)
    rw [beq_iff_eq.mp ok] at member
    rw [read] at active ⊢
    unfold emit at active ⊢
    split
    · exact member
    next h => simp [h] at active

#print axioms issued
end LoadedView

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson?
    (α := List (List LoadedView.Code × Plan)))
  IO.println (Lean.toJson (cases.map fun (c,p) => LoadedView.agrees c p)).compress
