namespace PageOrigin

-- Identity of the persisted target and discriminator (false represents Section).
structure Link where
  id : Nat
  page : Bool

def readPage (db : Nat → Option Nat) (l : Link) :=
  if l.page then db l.id else none

-- A new parent has no old links. A successful press associates its input.
inductive Build : List Link → List (Option Nat) → Prop
  | start : Build [] []
  | other : Build ls args → Build (⟨i,false⟩ :: ls) args
  | press : Build ls args → db i = some p →
      Build (⟨i,true⟩ :: ls) (readPage db ⟨i,true⟩ :: args)

theorem inputs (h : Build ls args) :
    ∀ x ∈ args, ∃ p, x = some p := by
  induction h with
  | start => simp
  | other _ ih => exact ih
  | press _ hit ih =>
    intro x hx
    rcases List.mem_cons.mp hx with rfl | mem
    · exact ⟨_,hit⟩
    · exact ih x mem

-- The query can reorder or omit rows. Visibility is needed at each yield.
theorem yielded {ls : List Link} (db : Nat → Option Nat) (l : Link)
    (origin : l ∈ ls) (scope : l.page = true)
    (visible : ∀ r ∈ ls, r.page = true → (db r.id).isSome = true) :
    ∃ p, readPage db l = some p := by
  have hit := visible l origin scope
  simpa [readPage,scope] using Option.isSome_iff_exists.mp hit

example : readPage (fun _ => none) ⟨7,true⟩ = none := rfl
#print axioms inputs
#print axioms yielded
end PageOrigin
