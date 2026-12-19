namespace ViewExit
inductive Value where
  | flag (b : Bool)
  | buffer (html : String)
  | attrs (controller action : String)
  | null
  | other
def boolean (v : Value) := ∃ b, v = .flag b
def optional (p : Value → Prop) (v : Value) := p v ∨ v = .null

-- Arbitrary effects between calls. Only normal exits are related.
variable {σ : Type}
abbrev Run (σ : Type) := σ → σ → Value → Prop
def Has (r : Run σ) (p : Value → Prop) := ∀ s t v, r s t v → p v
def truth : Value → Bool
  | .null | .flag false => false
  | _ => true
inductive Short (continueOn : Bool) (a b : Run σ) : Run σ where
  | stop : a s t v → truth v ≠ continueOn → Short continueOn a b s t v
  | more : a s m x → truth x = continueOn → b m t v → Short continueOn a b s t v

theorem chain {a b : Run σ} (k) (ha : Has a boolean) (hb : Has b boolean) :
    Has (Short k a b) boolean := by
  intro s t v h
  cases h with
  | stop h _ => exact ha _ _ _ h
  | more _ _ h => exact hb _ _ _ h

theorem editable {auth writable admin member : Run σ}
    (a : Has auth boolean) (w : Has writable boolean)
    (d : Has admin boolean) (m : Has member boolean) :
    Has (Short true auth (Short true writable (Short false admin member))) boolean :=
  chain true a (chain true w (chain false d m))

inductive Guard (pass : σ → σ → Bool → Prop) (body : Run σ) : Run σ where
  | skip : pass s t false → Guard pass body s t .null
  | take : pass s m true → body m t v → Guard pass body s t v

theorem guarded {r : Run σ} {p} (g) (h : Has r p) :
    Has (Guard g r) (optional p) := by
  intro s t v e
  cases e with
  | skip => exact .inr rfl
  | take _ x => exact .inl (h _ _ _ x)
#print axioms editable
#print axioms guarded
end ViewExit
