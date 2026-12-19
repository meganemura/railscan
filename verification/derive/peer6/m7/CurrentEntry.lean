import EntryJoin
namespace CurrentEntry
open EntryJoin

inductive Source where | session | oauth | api

structure Rules (V : Type) where
  sem : String → V → Prop
  resetValue : V
  owner : Source → V → Prop
  readUser : Source → V → V → Prop
  reset : sem "nil" resetValue
  belongs : ∀ k x y, owner k x → readUser k x y → has sem ["::User","nil"] y

-- One execution context. Expand nested writes in commit order, including
-- writes on exceptional exits. Restores may select a saved reachable value.
inductive Reach (r : Rules V) : V → Prop
  | reset : Reach r r.resetValue
  | store : Reach r prev → r.owner k x → r.readUser k x y → Reach r y
  | restore : Reach r saved → Reach r current → Reach r saved

theorem invariant {r : Rules V} (h : Reach r v) : has r.sem ["::User","nil"] v := by
  induction h with
  | reset => exact ⟨"nil",by simp,r.reset⟩
  | store _ owner val _ => exact r.belongs _ _ _ owner val
  | restore _ _ ih _ => exact ih

theorem entry {c : Cert} {r : Rules V} {ev : S → V → S → Prop}
    (valid : check live c = true)
    (decode : c.fallback = ["::User","nil"])
    (given : ∀ x, input = some x → has r.sem c.supplied x)
    (lookup : ∀ x u, ev s x u → Reach r x)
    (binding : Bind ev input s v t) : has r.sem c.entry v := by
  apply sound valid given _ binding
  intro x u h
  rw [decode]
  exact invariant (lookup x u h)
#print axioms invariant
#print axioms entry
end CurrentEntry
