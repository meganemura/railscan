import Choice

namespace Choice
abbrev Facts := Nat → Bool → Prop

-- Inverse image of a partial truth assignment. A map implementation may
-- forget a binding or keep either preimage at a collision.
def Transfers (p q : Facts) (f : Nat → Source) : Prop :=
  ∀ k v, q k v → ∃ n, p n v ∧ f n = .name k

inductive Derives : List Step → Facts → Nat → Bool → Prop where
  | hit {xs p n v} : p n v → Derives xs p n v
  | test {xs p q k b n v} :
      (∀ i w, q i w → p i w ∨ (i = k ∧ w = b)) →
      Derives xs q n v → Derives (.guard k b :: xs) p n v
  | constant {xs p f n v} : f n = Source.lit v → Derives (.assign f :: xs) p n v
  | copy {xs p q f n k v} :
      Transfers p q f → f n = .name k →
      Derives xs q k v → Derives (.assign f :: xs) p n v

theorem correct {xs p n v} (proof : Derives xs p n v)
    {e : Env} (run : Runs xs e) (agree : ∀ i w, p i w → e i = w) : e n = v := by
  induction proof generalizing e with
  | hit h => exact agree _ _ h
  | test add _ ih =>
    cases run with
    | guard prior truth =>
      apply ih prior
      intro i w h
      rcases add i w h with old | ⟨rfl,rfl⟩
      · exact agree i w old
      · exact truth
  | constant lit =>
    cases run with
    | assign => simp [lit, eval]
  | copy transfer key _ ih =>
    cases run with
    | assign f prior =>
      simp only [key, eval]
      apply ih prior
      intro i w h
      obtain ⟨j,known,eq⟩ := transfer i w h
      have before := agree j w known
      simpa [eq, eval] using before

end Choice
