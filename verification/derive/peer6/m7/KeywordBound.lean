import Body
open Body
namespace KeywordBound
inductive Fits (p : V → Prop) : List V → Prop where
  | empty : Fits p []
  | pair : p v → Fits p xs → Fits p (k::v::xs)

theorem put (base : Fits p xs) (val : p v) (ok : insertPair k v xs = some ys) :
    Fits p ys := by
  induction base generalizing ys with
  | empty => simp [insertPair] at ok; subst ys; exact .pair val .empty
  | @pair a rest old ha _ ih =>
    rw [insertPair] at ok
    split at ok
    · cases ok; exact .pair val (by assumption)
    · cases e : insertPair k v rest with
      | none => simp [e] at ok
      | some tail =>
        simp [e] at ok
        subst ys
        exact .pair ha (ih e)

theorem merge (extra : Fits p ys) (base : Fits p xs)
    (ok : mergePairs xs ys = some zs) : Fits p zs := by
  induction extra generalizing xs with
  | empty => simp [mergePairs] at ok; subst zs; exact base
  | @pair a rest k ha _ ih =>
    cases e : insertPair k a xs with
    | none => cases k <;> simp [mergePairs,e] at ok
    | some mid =>
      apply ih (put base ha e)
      cases k <;> simp [mergePairs,e] at ok <;> exact ok

#print axioms merge
end KeywordBound

namespace KeywordBound
theorem widen {p q : V → Prop} (h : Fits p xs) (sub : ∀ v, p v → q v) :
    Fits q xs := by
  induction h with
  | empty => exact .empty
  | pair v _ ih => exact .pair (sub _ v) ih

theorem joined (base : Fits p xs) (extra : Fits q ys)
    (ok : mergePairs xs ys = some zs) : Fits (fun v => p v ∨ q v) zs :=
  merge (widen extra (fun _ h => .inr h)) (widen base (fun _ h => .inl h)) ok

example (v : V) : mergePairs [.sym "data",v] [.sym "data",.null] =
    some [.sym "data",.null] := by rfl
#print axioms joined
end KeywordBound
