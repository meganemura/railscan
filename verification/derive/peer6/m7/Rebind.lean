import Body
open Body
namespace Rebind
-- One committed write to the same logical slot, an unrelated effect or
-- an exceptional exit. Cleanup is recorded before the final exit.
inductive Event where
  | put (v : V)
  | other
  | leave

def result (v : V) : List Event → Option V
  | [] => some v
  | .other::xs => result v xs
  | .put y::xs => result y xs
  | .leave::_ => none

theorem origin (ret : result init events = some v) :
    v = init ∨ Event.put v ∈ events := by
  induction events generalizing init with
  | nil => cases ret; exact Or.inl rfl
  | cons e xs ih =>
    cases e with
    | leave => cases ret
    | other => exact (ih ret).imp_right (List.mem_cons_of_mem _)
    | put y =>
      right
      rcases ih (init:=y) ret with eq|mem
      · subst v; simp
      · exact List.mem_cons_of_mem _ mem

theorem bound {P : V → Prop} (base : P init)
    (writes : ∀ y, Event.put y ∈ events → P y)
    (ret : result init events = some v) : P v :=
  (origin ret).elim (fun h => h.symm ▸ base) (writes v)

def optionalText (v : V) := v = .null ∨ ∃ s, v = .str s

theorem boundary (writes : ∀ y, Event.put y ∈ events → ∃ s, y = .str s)
    (ret : result .null events = some v) : optionalText v :=
  bound (P:=optionalText) (Or.inl rfl) (fun y h => Or.inr (writes y h)) ret

-- Physical map updates witnessed by the producer. Unknown calls may only
-- use the frame constructor after a separate noninterference proof.
inductive Writes (key : String) : Map → List Event → Map → Prop where
  | empty : Writes key m [] m
  | frame : read m key = read t key → Writes key t xs u → Writes key m (.other::xs) u
  | update : Writes key (write m key x) xs u → Writes key m (.put x::xs) u

theorem replay (trace : Writes key m xs u) :
    result (read m key) xs = some (read u key) := by
  induction trace with
  | empty => rfl
  | frame eq _ ih => rw [result,eq]; exact ih
  | update _ ih =>
    rw [result]
    simpa [Body.read,Body.write] using ih

theorem linked (ok : Allows w n body s (.normal v) post)
    (started : read initial key = .null)
    (cover : ∀ x t, Allows w n body s (.normal x) t →
      x = .null ∨ x = read t.locals key ∧ Writes key initial events t.locals)
    (writes : ∀ y, Event.put y ∈ events → ∃ text, y = .str text) : optionalText v := by
  rcases cover _ _ ok with z|⟨eq,trace⟩
  · exact Or.inl z
  · have h := replay trace
    rw [started,←eq] at h
    exact boundary writes h

theorem counter : result .null [.other,.put (.str "abc")] ≠ some .null := by
  intro h; cases h

#print axioms bound
#print axioms linked
end Rebind
