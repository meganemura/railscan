import Std
namespace LastWriteMap
variable {K V : Type} [DecidableEq K]

-- A chronological write log for one object, including alias writes.
-- none denotes deletion. Ruby nil is a value, not deletion.
abbrev Log (K V : Type) := List (K × Option V)

def lookup (xs : Log K V) (k : K) :=
  xs.foldl (fun v p => if p.1 = k then p.2 else v) none

def Bound (xs : Log K V) (keys : K → Prop) (values : V → Prop) :=
  ∀ k v, lookup xs k = some v → keys k ∧ values v

theorem empty : Bound ([] : Log K V) keys values := by
  simp [Bound,lookup]

theorem append (xs : Log K V) (p : K × Option V) (k : K) :
    lookup (xs ++ [p]) k = if p.1 = k then p.2 else lookup xs k := by
  simp [lookup]

theorem write (h : Bound (xs : Log K V) keys values)
    (new : ∀ v, value = some v → keys key ∧ values v) :
    Bound (xs ++ [(key,value)]) keys values := by
  intro k v eq
  rw [append] at eq
  by_cases same : key = k
  · subst k; exact new v (by simpa using eq)
  · exact h k v (by simpa [same] using eq)

theorem restore (h : Bound (xs : Log K V) keys values)
    (new : ∀ v, value = some v → keys key ∧ values v) :
    Bound (xs ++ [(key,bad),(key,value)]) keys values := by
  intro k v eq
  apply write h new k v
  by_cases same : key = k <;> simpa [lookup,List.foldl_append,same] using eq

inductive Item where
  | page | absent | other
  deriving DecidableEq

inductive Event where
  | skip
  | put (slug : String) (value : Item)
  | erase (slug : String)

def log : Event → Log String Item
  | .skip => []
  | .put k v => [(k,some v)]
  | .erase k => [(k,none)]

def valid : Event → Bool
  | .put _ x => x == .page
  | _ => true

theorem pages {events : List Event} (ok : events.all valid = true) :
    Bound (events.flatMap log) (fun _ => True) (· = .page) := by
  suffices aux : ∀ pre : Log String Item, Bound pre (fun _ => True) (· = .page) →
      Bound (pre ++ events.flatMap log) (fun _ => True) (· = .page) by
    simpa using aux [] empty
  induction events with
  | nil => intro pre h; simpa using h
  | cons e xs ih =>
    intro pre h
    simp only [List.all_cons,Bool.and_eq_true] at ok
    rw [List.flatMap_cons,← List.append_assoc]
    apply ih ok.2
    cases e with
    | skip => simpa [log] using h
    | erase k => exact write h (key := k) (value := none) (by simp)
    | put k v =>
      have hv : v = .page := by simpa [valid] using ok.1
      exact write h (key := k) (value := some v) (by simp [hv])

example : ¬ Bound (log (.put "x" .absent)) (fun _ => True) (· = .page) :=
  fun h => by have := (h "x" .absent (by decide)).2; contradiction
#print axioms pages
#print axioms restore
theorem present (xs : Log K V) (h : lookup xs k = some v) :
    k ∈ xs.map Prod.fst := by
  by_cases mem : k ∈ xs.map Prod.fst
  · exact mem
  have absent : ∀ (ys : Log K V), k ∉ ys.map Prod.fst → lookup ys k = none := by
    intro ys
    induction ys with
    | nil => simp [lookup]
    | cons a rest ih =>
      simp only [List.map_cons,List.mem_cons,not_or]
      rintro ⟨different,no⟩
      simpa [lookup,Ne.symm different] using ih no
  rw [absent xs mem] at h
  contradiction

def checkPages (xs : Log String Item) :=
  (xs.map Prod.fst).all fun k =>
    match lookup xs k with
    | none => true
    | some v => v == .page

theorem lastOnly (ok : checkPages xs = true) :
    Bound xs (fun _ => True) (· = .page) := by
  intro k v hit
  have yes := List.all_eq_true.mp ok k (present xs hit)
  simpa [hit] using yes

example : checkPages [("x",some .other),("x",some .page)] = true := by decide
example : checkPages [("x",some .other),("y",some .page)] = false := by decide
#print axioms lastOnly
end LastWriteMap
