namespace EditorExit
-- Fragment of script bodies. Exceptions have no normal witness.
inductive Stmt where
  | bind | assign | explicit (value : String)

inductive Normal : List Stmt → Option String → Prop where
  | fall : Normal [] none
  | bind : Normal rest v → Normal (.bind :: rest) v
  | assign : Normal rest v → Normal (.assign :: rest) v
  | ret : Normal (.explicit value :: rest) (some value)

theorem fallthrough (run : Normal script v)
    (plain : ∀ x ∈ script, x = .bind ∨ x = .assign) : v = none := by
  induction run with
  | fall => rfl
  | bind _ ih | assign _ ih => exact ih (fun x h => plain x (List.mem_cons_of_mem _ h))
  | ret => simp at plain

-- An ordered stack of independently supplied normal return relations.
variable {V : Type}
def pass (layers : List (V → V → Prop)) (x y : V) : Prop :=
  match layers with
  | [] => x = y
  | r :: rs => ∃ z, r x z ∧ pass rs z y

theorem preserves {layers : List (V → V → Prop)}
    (stable : ∀ r ∈ layers, ∀ z, r null z → z = null) (h : pass layers null y) :
    y = null := by
  induction layers with
  | nil => exact Eq.symm h
  | cons r rs ih =>
    obtain ⟨z,hz,next⟩ := h
    rw [stable r (by simp) z hz] at next
    exact ih (fun l m => stable l (List.mem_cons_of_mem _ m)) next

theorem editor {layers : List (V → V → Prop)} {decode : Option String → V}
    (run : Normal [.bind,.assign] v) (wire : decode none = null)
    (stable : ∀ r ∈ layers, ∀ z, r null z → z = null)
    (trace : pass layers (decode v) result) : result = null := by
  rw [fallthrough run (by simp),wire] at trace
  exact preserves stable trace

example : Normal [.bind,.assign,.explicit "x"] (some "x") := .bind (.assign .ret)
#print axioms editor
end EditorExit
