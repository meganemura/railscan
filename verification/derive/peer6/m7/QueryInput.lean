import Std
namespace QueryInput
inductive Value where
  | missing | scalar (s : String) | structured

def accepts : Value → Prop
  | .structured => False
  | _ => True

inductive Call (q search : Value) : Value → Prop where
  | index : Call q search q
  | show : Call q search q
  | create : Call q search search

theorem exact : (∀ v, Call q search v → accepts v) ↔ accepts q ∧ accepts search := by
  constructor
  · intro h; exact ⟨h _ .index,h _ .create⟩
  · rintro ⟨a,b⟩ v h; cases h <;> assumption

example : ¬ (∀ v, Call .missing .structured v → accepts v) :=
  fun h => h _ .create
#print axioms exact
end QueryInput
