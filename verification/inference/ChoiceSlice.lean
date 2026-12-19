namespace ChoiceSlice

abbrev Env := Nat → Nat
abbrev Live := Nat → Prop
def Agree (l : Live) (a b : Env) : Prop := ∀ n, l n → a n = b n
structure Select where
  dst : Nat
  cond : Nat
  yes : Nat
  no : Nat

-- Values may encode identities. Testing a local and copying a reference
-- have no user-defined effects in this fragment.
def step (c : Select) (a : Env) : Env :=
  fun n => if n = c.dst then (if a c.cond = 0 then a c.no else a c.yes) else a n

def need (c : Select) (l : Live) : Live :=
  fun k => (l k ∧ k ≠ c.dst) ∨ k = c.cond ∨ k = c.yes ∨ k = c.no

theorem kept {c : Select} {l : Live} {a b : Env} (h : Agree (need c l) a b) :
    Agree l (step c a) (step c b) := by
  intro n live
  by_cases same : n = c.dst
  · have t := h c.cond (.inr (.inl rfl))
    have y := h c.yes (.inr (.inr (.inl rfl)))
    have z := h c.no (.inr (.inr (.inr rfl)))
    simp [step, same, t, y, z]
  · simp [step, same, h n (.inl ⟨live, same⟩)]

def run : List Select → Env → Env
  | [], a => a
  | c :: cs, a => run cs (step c a)

inductive Slice : List Select → List Select → Live → Live → Prop where
  | done (l) : Slice [] [] l l
  | keep {cs ds l post} (c) : Slice cs ds l post →
      Slice (c :: cs) (c :: ds) (need c l) post
  | drop {cs ds l post} (c) : ¬ l c.dst → Slice cs ds l post →
      Slice (c :: cs) ds l post

theorem sound {cs ds pre post} (s : Slice cs ds pre post) {a b}
    (h : Agree pre a b) : Agree post (run cs a) (run ds b) := by
  induction s generalizing a b with
  | done => exact h
  | keep c _ ih => exact ih (kept h)
  | drop c dead _ ih =>
    rw [run]
    apply ih
    intro n live
    have different : n ≠ c.dst := by
      intro eq
      exact dead (eq ▸ live)
    simp [step, different, h n live]

end ChoiceSlice
