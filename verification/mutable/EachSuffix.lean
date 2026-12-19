namespace Sigfactory.EachSuffix

-- Only positions strictly after the current block's index are pending.
inductive Change (V : Type) where
  | keep | clear | shift | replace (x : V) | overwrite (x : V) | append (x : V)

variable {V : Type}

def applyChange (nilValue : V) (i : Nat) (a : List V) : Change V → List V
  | .keep => a
  | .clear => []
  | .shift => a.drop 1
  | .replace x => [x]
  | .overwrite x =>
    if i < a.length then a.set i x
    else a ++ List.replicate (i - a.length) nilValue ++ [x]
  | .append x => a ++ [x]

def bound (prior : V → Prop) : Change V → V → Prop
  | .clear | .replace _ => fun _ => False
  | .append x => fun y => prior y ∨ y = x
  | _ => prior

theorem step (nilValue : V) (i : Nat) (a : List V) (op : Change V)
    (prior : V → Prop) (ok : ∀ y ∈ a.drop (i+1), prior y) :
    ∀ y ∈ (applyChange nilValue i a op).drop (i+1), bound prior op y := by
  intro y h
  cases op with
  | keep => exact ok y h
  | clear => simp [applyChange] at h
  | replace x => simp [applyChange] at h
  | shift =>
    apply ok
    apply List.mem_of_mem_drop (i := 1)
    simpa [applyChange, List.drop_drop, Nat.add_comm] using h
  | overwrite x =>
    simp only [applyChange] at h
    split at h
    · rw [List.drop_set_of_lt (by omega)] at h
      exact ok y h
    · rw [List.drop_eq_nil_of_le (by simp; omega)] at h
      contradiction
  | append x =>
    simp only [applyChange, List.drop_append, List.mem_append] at h
    rcases h with left | right
    · exact Or.inl (ok y left)
    · exact Or.inr (List.mem_singleton.mp (List.mem_of_mem_drop right))

-- Halt (break/escape) has no successor. Both next and an ordinary
-- return from the block use advance. Redo retains the old argument.
inductive Move where | redo | advance
abbrev Edges (V : Type) := Nat → Change V → Move → Nat → Prop

inductive Visit (nilValue : V) (edge : Edges V) (inputs : List V → Prop) :
    Nat → Nat → List V → V → Prop where
  | start : inputs (x :: xs) → Visit nilValue edge inputs 0 0 (x :: xs) x
  | again : Visit nilValue edge inputs pc i a x → edge pc op .redo dst →
      Visit nilValue edge inputs dst i (applyChange nilValue i a op) x
  | advance : Visit nilValue edge inputs pc i a x → edge pc op .advance dst →
      (applyChange nilValue i a op).drop (i+1) = y :: ys →
      Visit nilValue edge inputs dst (i+1) (applyChange nilValue i a op) y

structure Closed (edge : Edges V) (inputs : List V → Prop)
    (held stock : Nat → V → Prop) : Prop where
  start : ∀ x xs, inputs (x :: xs) → held 0 x ∧ ∀ z ∈ xs, stock 0 z
  again : ∀ p op q x, edge p op .redo q → held p x →
    held q x ∧ ∀ z, bound (stock p) op z → stock q z
  advance : ∀ p op q x, edge p op .advance q → held p x →
    ∀ z, bound (stock p) op z → held q z ∧ stock q z

theorem sound {edge : Edges V} {inputs : List V → Prop} {held stock : Nat → V → Prop}
    {nilValue : V} {pc i : Nat} {a : List V} {v : V}
    (ok : Closed edge inputs held stock) (run : Visit nilValue edge inputs pc i a v) :
    held pc v ∧ ∀ z ∈ a.drop (i+1), stock pc z := by
  induction run with
  | start h => simpa using ok.start _ _ h
  | @again p i a x op q _ e ih =>
    obtain ⟨h, s⟩ := ok.again _ _ _ _ e ih.1
    exact ⟨h, fun z hz => s z (step nilValue i a op _ ih.2 z hz)⟩
  | @advance p i a x op q y ys _ e suffix ih =>
    have s := step nilValue i a op _ ih.2
    rw [suffix] at s
    have h := ok.advance _ _ _ _ e ih.1
    refine ⟨(h y (s y (by simp))).1, ?_⟩
    rw [← List.drop_drop, suffix]
    intro z hz
    exact (h z (s z (List.mem_of_mem_drop hz))).2

-- Array#select may fetch a different value at the current index after
-- the predicate. none models a missing slot, not an element equal to nil.
def slot (current : Option V → Prop) (tail : V → Prop) : Change V → Option V → Prop
  | .keep => current
  | .clear => fun z => z = none
  | .shift => fun z => z = none ∨ ∃ v, z = some v ∧ tail v
  | .replace x => fun z => z = some x ∨ z = none
  | .overwrite x => fun z => z = some x
  | .append x => fun z => current z ∨ (current none ∧ z = some x)

theorem reread (nilValue : V) (i : Nat) (a : List V) (op : Change V)
    (current : Option V → Prop) (tail : V → Prop)
    (here : current a[i]?) (later : ∀ y ∈ a.drop (i+1), tail y) :
    slot current tail op (applyChange nilValue i a op)[i]? := by
  cases op with
  | keep => exact here
  | clear => simp [slot, applyChange]
  | shift =>
    simp only [slot, applyChange, List.getElem?_drop]
    cases h : a[1+i]? with
    | none => exact Or.inl rfl
    | some x =>
      apply Or.inr
      refine ⟨x, rfl, later x ?_⟩
      apply List.mem_of_getElem? (i := 0)
      simpa [List.getElem?_drop, Nat.add_comm] using h
  | replace x => cases i <;> simp [slot, applyChange]
  | overwrite x =>
    simp only [slot, applyChange]
    split
    · simp [*]
    · have len : (a ++ List.replicate (i - a.length) nilValue).length = i := by
        simp; omega
      rw [List.getElem?_append_right (by omega), len, Nat.sub_self]
      rfl
  | append x =>
    simp only [slot, applyChange, List.getElem?_append]
    split
    · exact Or.inl here
    · rw [List.getElem?_eq_none (by omega)] at here
      cases i - a.length <;> simp [here]

structure SlotClosed (edge : Edges V) (inputs : List V → Prop)
    (stock : Nat → V → Prop) (cells : Nat → Option V → Prop) : Prop where
  start : ∀ x xs, inputs (x :: xs) → cells 0 (some x)
  again : ∀ p op q z, edge p op .redo q → (∃ t, cells p t) → slot (cells p) (stock p) op z → cells q z
  advance : ∀ p op q z, edge p op .advance q → (∃ t, cells p t) →
    bound (stock p) op z → cells q (some z)

variable {edge : Edges V} {inputs : List V → Prop} {held stock : Nat → V → Prop}
    {cells : Nat → Option V → Prop} {nilValue : V} {pc i : Nat} {a : List V} {v : V}

theorem present (ok : Closed edge inputs held stock)
    (sc : SlotClosed edge inputs stock cells) (run : Visit nilValue edge inputs pc i a v) :
    cells pc a[i]? := by
  induction run with
  | start h => simpa using sc.start _ _ h
  | @again p i a x op q prev e ih =>
    exact sc.again _ _ _ _ e ⟨_, ih⟩ (reread _ _ _ _ _ _ ih (sound ok prev).2)
  | @advance p i a x op q y ys prev e suffix ih =>
    have s := step nilValue i a op _ (sound ok prev).2
    rw [suffix] at s
    have eq := congrArg (fun xs => xs[0]?) suffix
    simp [List.getElem?_drop] at eq
    rw [eq]
    exact sc.advance _ _ _ _ e ⟨_, ih⟩ (s y (by simp))

-- A truthy advance contributes even when no next iteration exists.
theorem selected (ok : Closed edge inputs held stock)
    (sc : SlotClosed edge inputs stock cells) (run : Visit nilValue edge inputs pc i a v)
    {op : Change V} {accept : Nat → Change V → Prop} {out : V → Prop}
    (yes : accept pc op)
    (cover : ∀ p w z, accept p w → (∃ t, cells p t) →
      slot (cells p) (stock p) w z → out (z.getD nilValue)) :
    out ((applyChange nilValue i a op)[i]?.getD nilValue) := by
  have h := present ok sc run
  exact cover _ _ _ yes ⟨_, h⟩ (reread _ _ _ _ _ _ h (sound ok run).2)

-- No concrete caller enumeration is needed for an implication about
-- every input satisfying a supplied element predicate.
def stable (V : Type) : Edges V := fun _ w _ _ => w = .keep
def allFrom (P : V → Prop) (xs : List V) := ∀ x ∈ xs, P x

theorem origin (P : V → Prop)
    (run : Visit nilValue (stable V) (allFrom P) pc i a v) :
    P v ∧ ∃ y, a[i]? = some y ∧ P y := by
  have ok : Closed (stable V) (allFrom P) (fun _ => P) (fun _ => P) := by
    constructor
    · simp [allFrom]
    · rintro p op q x (e : op = .keep) h
      subst op
      exact ⟨h, fun _ hz => hz⟩
    · rintro p op q x (e : op = .keep) h z hz
      subst op
      exact ⟨hz, hz⟩
  have sc : SlotClosed (stable V) (allFrom P) (fun _ => P)
      (fun _ z => ∃ y, z = some y ∧ P y) := by
    constructor
    · simp [allFrom] <;> grind
    · rintro p op q z (e : op = .keep) _ hz
      subst op
      exact hz
    · rintro p op q z (e : op = .keep) _ hz
      subst op
      exact ⟨z, rfl, hz⟩
  exact ⟨(sound ok run).1, present ok sc run⟩

-- A hit uses the original yield. Even a foreign overwrite of the
-- current slot is harmless for future yields, unlike an append.
def preserves (P : V → Prop) : Edges V := fun _ w _ _ =>
  match w with
  | .append x => P x
  | _ => True

theorem hitOrigin (P : V → Prop)
    (run : Visit nilValue (preserves P) (allFrom P) pc i a v) : P v := by
  have h : ∀ p op m q, preserves P p op m q → ∀ z, bound P op z → P z := by
    intro p op m q
    cases op <;> simp [preserves, bound] <;> grind
  have ok : Closed (preserves P) (allFrom P) (fun _ => P) (fun _ => P) := by
    constructor
    · simp [allFrom]
    · exact fun p op q _ e hx => ⟨hx, h p op .redo q e⟩
    · intro p op q x e _ z hz
      have hz' := h p op .advance q e z hz
      exact ⟨hz', hz'⟩
  exact (sound ok run).1

-- Finite map traces ending in normal array completion. A redo emits
-- none. A next nil emits some nilValue. Break/escape have no done path
-- for the partial accumulator and require separate return analysis.
inductive Complete (edges : Nat → Option V → Nat → Prop) (done : Nat → Prop) :
    Nat → List V → Prop where
  | stop : done p → Complete edges done p []
  | again : edges p none q → Complete edges done q xs → Complete edges done p xs
  | emit : edges p (some x) q → Complete edges done q xs → Complete edges done p (x :: xs)

structure LiveCover (edges : Nat → Option V → Nat → Prop) (done live : Nat → Prop)
    (values : V → Prop) : Prop where
  stop : ∀ p, done p → live p
  pred : ∀ p v q, edges p v q → live q → live p
  record : ∀ p x q, edges p (some x) q → live q → values x

variable {edges : Nat → Option V → Nat → Prop} {done live : Nat → Prop}
    {values : V → Prop} {start : Nat} {xs : List V}

theorem mapped (ok : LiveCover edges done live values)
    (path : Complete edges done start xs) : live start ∧ allFrom values xs := by
  induction path with
  | stop h => exact ⟨ok.stop _ h, by simp [allFrom]⟩
  | again e _ ih => exact ⟨ok.pred _ _ _ e ih.1, ih.2⟩
  | emit e _ ih =>
    refine ⟨ok.pred _ _ _ e ih.1, ?_⟩
    simpa [allFrom] using And.intro (ok.record _ _ _ e ih.1) ih.2

-- Nothing about misses, fallback, or break follows from a hit bound.
theorem mappedHit (ok : LiveCover edges done live values)
    (path : Complete edges done start xs)
    (hit : Visit nilValue (stable V) (fun ys => ys = xs) pc i a v) :
    values v := by
  have init := (mapped ok path).2
  have lift : Visit nilValue (stable V) (allFrom values) pc i a v := by
    induction hit with
    | start h => exact .start (h.symm ▸ init)
    | again _ e ih => exact .again ih e
    | advance _ e eq ih => exact .advance ih e eq
  exact (origin values lift).1

inductive LookupResult (nilValue : V) (xs : List V) : V → Prop where
  | miss : LookupResult nilValue xs nilValue
  | found {pc i : Nat} {a : List V} : Visit nilValue (stable V) (fun ys => ys = xs) pc i a x →
      LookupResult nilValue xs x

theorem mappedSend (ok : LiveCover edges done live values)
    (path : Complete edges done start xs) (ret : LookupResult nilValue xs v)
    (safe : Bool) (sent : safe = true → v ≠ nilValue) :
    values v ∨ (safe = false ∧ v = nilValue) := by
  cases ret with
  | miss =>
    cases safe with
    | false => exact .inr ⟨rfl, rfl⟩
    | true => exact False.elim (sent rfl rfl)
  | found h => exact .inl (mappedHit ok path h)

end Sigfactory.EachSuffix
