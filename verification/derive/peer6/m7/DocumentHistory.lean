import DatedDocument
namespace DocumentHistory
open DatedDocument

structure State where
  current : Value
  raw : Value
  original : Value
  previous : Option (Value × Value)

def PairOK : Option (Value × Value) → Prop
  | none => True
  | some (a,b) => InDomain false a ∧ InDomain false b

def Valid (s : State) := InDomain false s.current ∧ InDomain false s.raw ∧
  InDomain false s.original ∧ PairOK s.previous

-- Ordinary JSON, no date coercion. No claims about dirty detection:
-- either a pair or no change is allowed at every comparison.
inductive Step : State → State → Prop
  | load s bytes v : InDomain false v →
      Step s ⟨v,.atom bytes,v,none⟩
  | write s before v : InDomain false before → InDomain false v →
      Step s {s with current := v, raw := before}
  | restore s : Step s {s with current := s.original, raw := s.original}
  | save s bytes (dirty : Bool) :
      Step s ⟨s.current,.atom bytes,s.current,
        if dirty then some (s.original,s.current) else none⟩
  | clear s : Step s {s with previous := none}

theorem preserve {s t} (h : Valid s) (step : Step s t) : Valid t := by
  obtain ⟨c,r,o,p⟩ := h
  cases step with
  | load _ _ hv => exact ⟨hv,.atom,hv,trivial⟩
  | write _ _ hb hv => exact ⟨hv,hb,o,p⟩
  | restore => exact ⟨o,o,o,p⟩
  | save _ d =>
    refine ⟨c,.atom,c,?_⟩
    cases d
    · trivial
    · exact ⟨o,c⟩
  | clear => exact ⟨c,r,o,trivial⟩

inductive Run : State → State → Prop
  | start s : Run s s
  | next {s t u} : Run s t → Step t u → Run s u

theorem normal {s t} (h : Valid s) (run : Run s t) (dirty : Bool) :
    Valid t ∧ PairOK (if dirty then some (t.original,t.current) else none) ∧
    InDomain false (t.previous.map Prod.fst |>.getD (.atom .nil)) := by
  have ht : Valid t := by
    induction run with
    | start => exact h
    | next _ step ih => exact preserve ih step
  refine ⟨ht,?_,?_⟩
  · cases dirty
    · trivial
    · exact ⟨ht.2.2.1,ht.1⟩
  · have hp := ht.2.2.2
    cases e : t.previous with
    | none => exact .atom
    | some x =>
      rw [e] at hp
      exact hp.1

example : ¬ InDomain false (.array [.temporal .date]) := by
  intro h
  cases h with
  | array all =>
    cases all _ (List.mem_cons_self ..) with
    | temporal e => cases e
#print axioms normal
end DocumentHistory
