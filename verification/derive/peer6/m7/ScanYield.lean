namespace ScanYield
inductive V where
  | str (text : String)
  | flag (b : Bool)
  | array (xs : List V)
  | other

def Text (v : V) := ∃ s, v = .str s
def Strings (xs : List V) := ∀ v ∈ xs, Text v

variable {S : Type}

inductive Control where
  | proceed (ignored : V)
  | escape (value : V)

-- A private scan result has no exposed array alias. A block can change
-- other state, and can escape before the iteration completes.
inductive Each (block : V → S → Control → S → Prop) :
    List V → S → List V → Option V → S → Prop where
  | empty : Each block [] s [] none s
  | more : block x s (.proceed ignored) u → Each block xs u args result t →
      Each block (x::xs) s (x::args) result t
  | stop : block x s (.escape v) t → Each block (x::xs) s [x] (some v) t

theorem arguments {xs args r s t} {block : V → S → Control → S → Prop}
    (scan : Strings xs) (run : Each block xs s args r t) : Strings args := by
  induction run with
  | empty => exact scan
  | more _ _ ih =>
    intro v h
    rcases List.mem_cons.mp h with head|tail
    · exact scan _ (List.mem_cons.mpr (.inl head))
    · exact ih (fun x hx => scan x (List.mem_cons_of_mem _ hx)) v tail
  | stop =>
    intro v h
    exact scan v (List.mem_cons.mpr (.inl (List.mem_singleton.mp h)))

theorem result {xs args r s t} {block : V → S → Control → S → Prop}
    (regular : ∀ x s v t, ¬ block x s (.escape v) t)
    (run : Each block xs s args r t) :
    r.getD (.array xs) = .array xs ∧ args = xs := by
  suffices r = none ∧ args = xs by simp [this.1,this.2]
  induction run with
  | empty => exact ⟨rfl,rfl⟩
  | more _ _ ih => exact ⟨ih.1,by rw [ih.2]⟩
  | stop h => exact False.elim (regular _ _ _ _ h)

-- When the block is absent, only the empty array can return normally.
theorem absent {xs args r} {s t : S}
    (run : Each (fun _ _ _ _ => False) xs s args r t) : xs = [] := by
  cases run with
  | empty => rfl
  | more h | stop h => cases h

example : Each (fun _ _ _ _ => True) [.str "x"] () [.str "x"]
    (some (.flag false)) () := .stop trivial
#print axioms arguments
#print axioms result
#print axioms absent
end ScanYield
