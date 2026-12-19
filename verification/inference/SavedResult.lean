-- Top of stack first. The prefix consumed by the call contains the
-- arguments and receiver, starting with the RHS. The send may return
-- any value. Its ordinary completion must respect the MRI stack effect.
namespace Sigfactory.SavedResult

variable {α : Type}

def setn (depth : Nat) (value : α) (stack : List α) : List α :=
  stack.take depth ++ value :: stack.drop (depth + 1)

def send (consumed : Nat) (result : α) (stack : List α) : List α :=
  result :: stack.drop consumed

theorem saved (rhs receiver old answer : α) (args rest : List α) :
    (send (args.length + 2) answer
      (setn (args.length + 2) rhs (rhs :: args ++ [receiver, old] ++ rest))).tail =
      rhs :: rest := by
  induction args with
  | nil => rfl
  | cons a args ih =>
    simp [send, setn, List.drop, List.take, List.append_assoc] at *

-- Quantification is over the actual runtime choices, including unseen
-- receivers and replacements. A finite observation cannot supply covers.
theorem agree {D : Type} (observed : List D) (possible : D → Prop)
    (covers : ∀ d, possible d → d ∈ observed)
    (returns : D → α → Prop) (rhs : α)
    (verified : ∀ d ∈ observed, ∀ v, returns d v → v = rhs)
    {chosen : D} (live : possible chosen) {value : α}
    (normal : returns chosen value) : value = rhs :=
  verified chosen (covers chosen live) value normal

end Sigfactory.SavedResult
