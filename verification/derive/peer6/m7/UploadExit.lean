import TailYield
open Body TailYield
namespace UploadExit
-- Current.set forwards the block result on ordinary exits. The zero-arity
-- Ruby adapter must discard the argument without changing visible locals.
def accepted (v : V) := v = .bool true

theorem redirect (head : Contract go name b s (fun _ => True) accepted)
    (cb : (yieldOne go name x b).run s = (.ok (.ok v),t)) :
    accepted v := preserves head trivial cb

inductive TrySend (dispatch : V → V → Prop) : V → V → Prop where
  | absent : TrySend dispatch x .null
  | present : dispatch x y → TrySend dispatch x y

def maps (f : V → V → Prop) (P Q : V → Prop) :=
  ∀ x y, P x → f x y → Q y ∨ y = .null

theorem liftTry (h : maps f P Q) (nil : ∀ z, f .null z → z = .null)
    (xok : P x ∨ x = .null) (run : TrySend f x y) : Q y ∨ y = .null := by
  cases run with
  | absent => exact .inr rfl
  | present d =>
    rcases xok with p | e
    · exact h _ _ p d
    · subst x; exact .inr (nil _ d)

theorem attachment (r : maps f A B) (o : maps g B C)
    (fnil : ∀ z, f .null z → z = .null) (gnil : ∀ z, g .null z → z = .null)
    (start : A x ∨ x = .null) (first : TrySend f x y) (second : TrySend g y z) :
    C z ∨ z = .null :=
  liftTry o gnil (liftTry r fnil start first) second

#print axioms redirect
#print axioms attachment
end UploadExit
