namespace HashFetch
inductive Tag where
  | integer | string | nil | flag | other
  deriving DecidableEq, Repr
inductive Info where
  | absent | exact (t : Tag) | unknown
  deriving DecidableEq, Repr

-- Normal Hash#fetch with one argument. Absence is exceptional.
def fits : Info → Option Tag → Prop
  | .absent, v => v = none
  | .exact t, v => v = none ∨ v = some t
  | .unknown, _ => True

def join : Info → Info → Info
  | .absent, x | x, .absent => x
  | .exact x, .exact y => if x = y then .exact x else .unknown
  | _, _ => .unknown

theorem both (h : fits a v ∨ fits b v) : fits (join a b) v := by
  cases a <;> cases b <;> simp only [join] <;> try split
  all_goals simp_all [fits] <;> grind

inductive Target where
  | must | may | disjoint
  deriving DecidableEq
abbrev Cell := Nat × String
abbrev State := Cell → Option Tag
abbrev Abstract := Cell → Info

def covered (s : State) (a : Abstract) := ∀ k, fits (a k) (s k)
def resolves (aliasing : Cell → Target) (dest : Cell) :=
  ∀ k, (aliasing k = .must → k = dest) ∧ (aliasing k = .disjoint → k ≠ dest)

def update (a : Abstract) (targets : Cell → Target) (rhs : Info) : Abstract :=
  fun k => match targets k with
    | .must => rhs
    | .disjoint => a k
    | .may => join (a k) rhs

def store (s : State) (dest : Cell) (t : Tag) : State :=
  fun k => if k = dest then some t else s k

theorem write (prior : covered s a) (aliasing : resolves targets d)
    (value : fits rhs (some t)) :
    covered (store s d t) (update a targets rhs) := by
  intro k
  unfold update store
  cases eq : targets k with
  | must => simpa [(aliasing k).1 eq] using value
  | disjoint => simpa [(aliasing k).2 eq] using prior k
  | may =>
    by_cases h : k = d <;> simp only [h,ite_true,ite_false]
    · exact both (.inr value)
    · exact both (.inl (prior k))

inductive Steps : State → Abstract → Prop where
  | fresh : Steps (fun _ => none) (fun _ => .absent)
  | set : Steps s a → resolves targets d → fits rhs (some t) →
      Steps (store s d t) (update a targets rhs)
  | left {b : Abstract} : Steps s a → Steps s (fun k => join (a k) (b k))
  | right {a : Abstract} : Steps s b → Steps s (fun k => join (a k) (b k))

theorem invariant (run : Steps s a) : covered s a := by
  induction run with
  | fresh => intro k; rfl
  | set _ h v ih => exact write ih h v
  | left _ ih => intro k; exact both (.inl (ih k))
  | right _ ih => intro k; exact both (.inr (ih k))
end HashFetch

namespace HashFetch
theorem fetch (run : Steps s a) (summary : a k = .exact t) (normal : s k = some v) :
    v = t := by
  have h := invariant run k
  simpa [summary,normal,fits] using h

theorem recover (known : targets k = Target.must) :
    update a targets (.exact t) k = .exact t := by simp [update,known]

theorem noRecovery (unknown : a k = Info.unknown) (maybe : targets k = Target.may) :
    update a targets rhs k = .unknown := by cases rhs <;> simp [update,maybe,unknown,join]

theorem tainted (maybe : targets k ≠ Target.disjoint) :
    update a targets .unknown k = .unknown := by
  cases eq : targets k <;> cases hx : a k <;> simp_all [update,join]

example : join .unknown (.exact .integer) = .unknown := by rfl
example : join .absent (.exact .integer) = .exact .integer := by rfl
example : join (.exact .nil) (.exact .integer) = .unknown := by rfl
#print axioms fetch
#print axioms recover
#print axioms noRecovery
#print axioms tainted
end HashFetch

namespace HashFetch
def fallback (v : Option Tag) (defaultTag : Tag) := v.getD defaultTag

theorem withDefault (run : Steps s a) (summary : a k = .exact t) :
    fallback (s k) d ∈ [t,d] := by
  cases eq : s k with
  | none => simp [fallback]
  | some v => simp [fallback,fetch run summary eq]

theorem unknownDefault (run : Steps s a) (summary : a k = .exact t)
    (present : s k ≠ none) : fallback (s k) d = t := by
  cases eq : s k with
  | none => contradiction
  | some v => simp [fallback,fetch run summary eq]

#print axioms withDefault
end HashFetch
