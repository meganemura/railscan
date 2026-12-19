/- Ordinary lookup after lexical and singleton resolution.
   An entry is a semantic identity including its environment and visibility.
   A barrier represents undef or a dispatch form we cannot justify. -/
inductive Slot where
  | absent
  | barrier
  | hit (id : Nat)

def first : List Slot → Option Nat
  | [] | .barrier :: _ => none
  | .hit id :: _ => some id
  | .absent :: xs => first xs

-- No restriction on the suffix, even when the chain grows.
theorem lookup_append (p tail : List Slot) (d : Nat) (h : first p = some d) :
    first (p ++ tail) = some d := by
  induction p with
  | nil => simp [first] at h
  | cons a p ih =>
    cases a with
    | absent => exact ih h
    | barrier => simp [first] at h
    | hit => exact h

-- Entry closure and preservation are obligations of the source analysis.
inductive Reach {S : Type} (entry : S → Prop) (step : S → S → Prop) : S → Prop
  | start {s} : entry s → Reach entry step s
  | next {s t} : Reach entry step s → step s t → Reach entry step t

theorem cover {S : Type} (entry inv atSend : S → Prop) (step : S → S → Prop)
    (chain : S → List Slot) (required : List Nat)
    (init : ∀ s, entry s → inv s)
    (keep : ∀ s t, inv s → step s t → inv t)
    (cert : ∀ s, inv s → atSend s →
      ∃ p tail d, chain s = p ++ tail ∧ first p = some d ∧ d ∈ required)
    {s} (r : Reach entry step s) (call : atSend s) :
    ∃ d ∈ required, first (chain s) = some d := by
  have stable : ∀ t, Reach entry step t → inv t := by
    intro t h
    induction h with
    | start e => exact init _ e
    | next _ st ih => exact keep _ _ ih st
  obtain ⟨p, tail, d, eq, hit, mem⟩ := cert s (stable _ r) call
  exact ⟨d, mem, eq.symm ▸ lookup_append p tail d hit⟩

-- A finite witness need not trust the producer's traversal order.
structure Node where
  dispatch : Option (List Slot)
  edges : List Nat

def valid (g : Nat → Option Node) (roots seen ids : List Nat) : Prop :=
  (∀ s ∈ roots, s ∈ seen) ∧
  ∀ s ∈ seen, ∃ n, g s = some n ∧ (∀ t ∈ n.edges, t ∈ seen) ∧
    ∀ c, n.dispatch = some c → ∃ d ∈ ids, first c = some d

def edge (g : Nat → Option Node) (s t : Nat) : Prop :=
  ∃ n, g s = some n ∧ t ∈ n.edges

theorem replay {g : Nat → Option Node} {roots seen ids : List Nat}
    (ok : valid g roots seen ids) {s : Nat}
    (r : Reach (· ∈ roots) (edge g) s)
    {n : Node} {c : List Slot} (atNode : g s = some n) (dispatch : n.dispatch = some c) :
    ∃ d ∈ ids, first c = some d := by
  have closed : ∀ i, Reach (· ∈ roots) (edge g) i → i ∈ seen := by
    intro i h
    induction h with
    | start e => exact ok.1 _ e
    | next _ step ih =>
      obtain ⟨a, ha, he⟩ := step
      obtain ⟨b, hb, hc, _⟩ := ok.2 _ ih
      have eq := Option.some.inj (ha.symm.trans hb)
      subst b
      exact hc _ he
  obtain ⟨b, hb, _, proof⟩ := ok.2 s (closed _ r)
  have eq := Option.some.inj (atNode.symm.trans hb)
  subst b
  exact proof c dispatch
