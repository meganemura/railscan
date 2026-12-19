import FinderPair
open StoryFinder FinderPair
namespace FinderRoute
variable {S : Type}

inductive AfterAdmin (live : S → Prop) (effect : S → S → Prop) : S → S → Prop
  | start : live s → AfterAdmin live effect s s
  | step : AfterAdmin live effect s m → effect m t → AfterAdmin live effect s t

theorem stillLive (path : AfterAdmin live effect s t)
    (keep : ∀ i j, live i → effect i j → live j) : live t := by
  induction path with
  | start h => exact h
  | step _ e ih => exact keep _ _ ih e

inductive NormalRead (live : S → Prop) (effect : S → S → Prop)
    (fallback : S → S → Result → Prop) (finish : S → Result → Prop) : Result → Prop
  | byShort : NormalRead live effect fallback finish .story
  | noAdmin : NormalRead live effect fallback finish .missing
  | byPrimary : AfterAdmin live effect s t → fallback s t r →
      (live t → finish t r) → NormalRead live effect fallback finish r

theorem narrow {live : S → Prop} {effect : S → S → Prop}
    (h : NormalRead live effect fallback finish r)
    (each : ∀ i j, AfterAdmin live effect i j → fallback i j .many →
      live j ∧ ¬finish j .many) : r ≠ .many := by
  intro eq
  subst r
  cases h with
  | byPrimary path f use =>
    obtain ⟨l,blocked⟩ := each _ _ path f
    exact blocked (use l)

#print axioms narrow
end FinderRoute

namespace FinderRoute
variable {S : Type}
theorem iffNarrow {live : S → Prop} {effect : S → S → Prop}
    {fallback : S → S → Result → Prop} {finish : S → Result → Prop} :
    (∀ r, NormalRead live effect fallback finish r → r ≠ .many) ↔
    ∀ i j, AfterAdmin live effect i j → fallback i j .many →
      live j ∧ ¬finish j .many := by
  constructor
  · intro good i j path hit
    constructor
    · apply Classical.byContradiction
      intro absent
      exact good _ (.byPrimary path hit (fun l => False.elim (absent l))) rfl
    · intro ok
      exact good _ (.byPrimary path hit (fun _ => ok)) rfl
  · exact fun test _ h => narrow h test

theorem rbs {live : S → Prop} {effect : S → S → Prop}
    (model : String) (h : NormalRead live effect fallback finish r)
    (keep : ∀ i j, live i → effect i j → live j)
    (blocked : ∀ t, ¬finish t .many) : accepts model (model ++ "?") r :=
  .inl ⟨rfl,narrow h (fun _ _ p _ => ⟨stillLive p keep,blocked _⟩)⟩
#print axioms iffNarrow
#print axioms rbs
end FinderRoute
