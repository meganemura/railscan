namespace MacroNames
inductive V where
  | name (key : String)
  | opts
  | other

def symbol (v : V) := ∃ k, v = .name k

-- No block appended by these macros. Each yields for side effects and
-- returns its receiver on ordinary completion, without a break.
inductive Install (step : S → V → S → Prop) : List V → S → List V → S → Prop where
  | empty : Install step [] s [] s
  | more : step s v t → Install step xs t ys u → Install step (v::xs) s (v::ys) u

theorem same (h : Install step xs s ys t) : ys = xs := by
  induction h with
  | empty => rfl
  | more _ _ ih => rw [ih]

theorem names {keys : List String} (h : Install step (keys.map V.name) s ys t) :
    ∀ v ∈ ys, symbol v := by
  rw [same h]
  intro v hv
  obtain ⟨k,_,rfl⟩ := List.mem_map.mp hv
  exact ⟨k,rfl⟩
#print axioms names
end MacroNames
