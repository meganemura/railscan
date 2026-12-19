import Std
namespace TokenCache
-- Outer none is an undefined ivar. some none is a cached miss.
abbrev Cache := Option (Option Nat)
def fetch (c : Cache) (lookup : Option Nat) := c.getD lookup

inductive Mode where
  | initial | oauth | api | session
inductive Reach : Mode → Cache → Prop where
  | fresh : Reach .initial none
  | read : Reach m c → Reach m (some (fetch c x))
  | oauth : Reach m c → fetch c x = some t → Reach .oauth (some (some t))
  | api : Reach m c → Reach .api c
  | session : Reach m c → Reach .session c

theorem stable (h : Reach m c) (guard : m = .oauth) :
    ∃ t, c = some (some t) := by
  induction h with
  | fresh | api | session => contradiction
  | oauth => exact ⟨_,rfl⟩
  | read _ ih =>
    obtain ⟨t,rfl⟩ := ih guard
    exact ⟨t,rfl⟩

theorem receiver (h : Reach .oauth c) :
    ∃ t, ∀ x, fetch c x = some t := by
  obtain ⟨t,rfl⟩ := stable h rfl
  exact ⟨t,fun _ => rfl⟩

example : fetch (some none) (some 1) = none := rfl
example : ¬ Reach .oauth (some none) := by
  intro h
  obtain ⟨_,bad⟩ := stable h rfl
  cases bad
#print axioms receiver
end TokenCache
