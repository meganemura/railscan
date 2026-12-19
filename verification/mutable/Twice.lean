import Inner
namespace Mutable.Inner
open Observer

-- One captured array. Each entry performs the selected operation pair,
-- followed by the same append. A foreign reader leaves the standard
-- reset in place but substitutes its yield. No other effects.
def next (l : Lookup) (a tail : List Tag) :=
  (if l = .ignoreReset then a else [.token]) ++ tail

def valid (tail : List Tag) : List Lookup → List Tag → Prop
  | [], _ => True
  | l::ls, a => eligible (observe l a) = true ∧ valid tail ls (next l a tail)

def gate (cs : List Lookup) (a tail : List Tag) :=
  permits true cs a && cs.all fun l => permits true cs (next l a tail)

theorem twice {cs a tail} (ne : cs ≠ []) :
    gate cs a tail = true ↔
      ∀ ls : List Lookup, (∀ l ∈ ls, l ∈ cs) → valid tail ls a := by
  constructor
  · intro ok
    obtain ⟨first,second⟩ := Bool.and_eq_true_iff.mp ok
    have step (b : List Tag) (good : permits true cs b = true) (l) (mem : l ∈ cs) :
        permits true cs (next l b tail) = true := by
      by_cases ig : Lookup.ignoreReset ∈ cs
      · have init := List.all_eq_true.mp (Bool.and_eq_true_iff.mp good).2 _ ig
        have after := List.all_eq_true.mp second _ ig
        have extra := List.all_eq_true.mp (Bool.and_eq_true_iff.mp after).2 _ ig
        simp [observe,eligible,next] at init extra
        cases l with
        | ignoreReset =>
          refine Bool.and_eq_true_iff.mpr ⟨(Bool.and_eq_true_iff.mp good).1,List.all_eq_true.mpr ?_⟩
          intro k hk
          cases k with
          | ignoreReset => simp [next,observe,eligible,init]; exact ⟨init.2,extra.2.2⟩
          | standard => simp [observe,applyEdit,span,Sigfactory.ArrayGap.splice,eligible,tag]
          | yieldForeign => exact False.elim (by rw [mayReplaceRead hk] at good; contradiction)
        | standard => simpa [next] using List.all_eq_true.mp second .standard mem
        | yieldForeign => simpa [next] using List.all_eq_true.mp second .yieldForeign mem
      · have diff : l ≠ .ignoreReset := by rintro rfl; contradiction
        simpa [next,diff] using List.all_eq_true.mp second _ mem
    intro ls
    clear ok second
    induction ls generalizing a with
    | nil => simp [valid]
    | cons l ls ih =>
      intro sub
      have hl := sub l (by simp)
      exact ⟨List.all_eq_true.mp (Bool.and_eq_true_iff.mp first).2 _ hl,
        ih (step a first l hl) (fun x hx => sub x (by simp [hx]))⟩
  · intro all
    simp [gate,permits,ne,List.all_eq_true]
    exact ⟨fun l h => (all [l] (by simpa using h)).1,
      fun l h k hk => (all [l,k] (by simp [h,hk])).2.1⟩

-- The append must be fixed. Appending a foreign value only after
-- the second read invalidates the third, despite a clean first pair.
example :
    gate [.ignoreReset] [.token] [.token] = true ∧
    eligible (observe .ignoreReset
      (next .ignoreReset (next .ignoreReset [.token] [.token]) [.external])) = false ∧
    gate [.standard] [.token] [.external] = true ∧
    gate [.standard,.ignoreReset] [.token] [.external] = false := by decide +kernel

#print axioms twice
end Mutable.Inner
