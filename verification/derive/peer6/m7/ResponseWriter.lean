import Lean
namespace ResponseWriter

inductive Request where
  | body | header
  deriving DecidableEq

variable {V : Type}

structure API (V : Type) where
  text : V → Prop
  nil : V → Prop
  returns : V → Request → V → Prop

def allowed (a : API V) (q : Request) (v : V) :=
  a.text v ∨ (q = .header ∧ a.nil v)

def conforms (a : API V) (x : V) :=
  ∀ q v, a.returns x q v → allowed a q v

inductive Stored (a : API V) (X : V → Prop) : V → Prop where
  | setter : X x → Stored a X x
  | fetched : conforms a x → Stored a X x
  | step : Stored a X x → (conforms a x → conforms a y) → Stored a X y

theorem response {X : V → Prop} {a : API V} (bound : ∀ x, X x → conforms a x) (h : Stored a X s) :
    conforms a s := by
  induction h with
  | setter arg => exact bound _ arg
  | fetched ok => exact ok
  | step _ preserves ih => exact preserves ih

theorem characterize {X : V → Prop} (a : API V) :
    (∀ x, X x → conforms a x) ↔
    (∀ x, Stored a X x → ∀ q v, a.returns x q v → allowed a q v) :=
  ⟨fun bound _ h => response bound h,fun ok x arg => ok x (.setter arg)⟩

theorem bodyText {X : V → Prop} (a : API V) (bound : ∀ x, X x → conforms a x)
    (h : Stored a X s) (read : a.returns s .body v) : a.text v := by
  simpa [allowed] using response bound h .body v read

theorem headerOptional {X : V → Prop} (a : API V) (bound : ∀ x, X x → conforms a x)
    (h : Stored a X s) (read : a.returns s .header v) : a.text v ∨ a.nil v := by
  simpa [allowed] using response bound h .header v read

#print axioms characterize
#print axioms bodyText
#print axioms headerOptional
end ResponseWriter

namespace LiteralOverload
variable {V : Type}
def contract (T : V → Prop) (normal : V → V → Prop) :=
  ∀ X : V → Prop, (∀ x, X x → T x) → ∀ x y, X x → normal x y → X y

def literal (a : V) (normal : V → V → Prop) := ∀ y, normal a y → y = a

theorem redundant (T : V → Prop) (a : V) (allowed : T a) (normal : V → V → Prop) :
    contract T normal ∧ literal a normal ↔ contract T normal := by
  refine ⟨And.left,fun h => ⟨h,?_⟩⟩
  intro y call
  exact h (fun v => v = a) (fun v eq => eq.symm ▸ allowed) a y rfl call

theorem exact (T : V → Prop) (normal : V → V → Prop) :
    contract T normal ↔ ∀ a, T a → literal a normal := by
  constructor
  · exact fun h a ok => ((redundant T a ok normal).mpr h).2
  · intro h X bound a y arg call
    rw [h a (bound a arg) y call]
    exact arg

#print axioms redundant
#print axioms exact
end LiteralOverload
