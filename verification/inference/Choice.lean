namespace Choice

-- Only reads of local truth values and simultaneous writes are
-- admitted between tests. All other operations discard the proof.
abbrev Env := Nat → Bool
inductive Source where
  | name : Nat → Source
  | lit : Bool → Source

def eval (e : Env) : Source → Bool
  | .lit b => b
  | .name n => e n

inductive Step where
  | guard : Nat → Bool → Step
  | assign : (Nat → Source) → Step
  | barrier : Step

inductive Runs : List Step → Env → Prop where
  | initial (e) : Runs [] e
  | guard {xs e n v} : Runs xs e → e n = v → Runs (.guard n v :: xs) e
  | assign {xs e} (f : Nat → Source) : Runs xs e →
      Runs (.assign f :: xs) (fun k => eval e (f k))
  | barrier {xs e} (next : Env) : Runs xs e → Runs (.barrier :: xs) next

def predict : List Step → Nat → Option Bool
  | [], _ => none
  | .barrier :: _, _ => none
  | .guard k v :: xs, n => if n = k then some v else predict xs n
  | .assign f :: xs, n =>
    match f n with
    | .name old => predict xs old
    | .lit v => some v

theorem sound {xs e} (run : Runs xs e) (n : Nat) (v : Bool)
    (h : predict xs n = some v) : e n = v := by
  induction run generalizing n with
  | initial => cases h
  | barrier => cases h
  | guard _ eq ih =>
    rw [predict] at h
    split at h
    · rename_i same
      rw [same, eq]
      exact Option.some.inj h
    · exact ih n h
  | assign f _ ih =>
    rw [predict] at h
    dsimp only
    cases eq : f n with
    | name old =>
      rw [eq] at h
      exact ih old h
    | lit b =>
      rw [eq] at h
      cases h
      rfl

end Choice
