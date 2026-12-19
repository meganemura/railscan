import RecordHeap
namespace RecordHeap.Rules

-- A rule observes a projection of the heap. None is exceptional;
-- some none is a normal nil. T is the non-nil arm of its signature.
variable {α : Type}
def Contains (T : α → Prop) (nullable : Bool) : Option α → Prop
  | none => nullable = true
  | some a => T a

def Sound (run : Heap → Option (Option α)) (T : α → Prop) (nullable : Bool) :=
  ∀ h v, run h = some v → Contains T nullable v

theorem characterization (run : Heap → Option (Option α)) (T : α → Prop) (n : Bool) :
    Sound run T n ↔
      (∀ h, run h = some none → n = true) ∧
      (∀ h a, run h = some (some a) → T a) := by
  constructor
  · intro ok
    exact ⟨fun h e => ok h none e, fun h a e => ok h (some a) e⟩
  · rintro ⟨z,s⟩ h (_|a) e
    · exact z h e
    · exact s h a e

theorem projected (read : Heap → Option α) :
    Sound (fun h => some (read h)) (fun _ => True) false ↔
    ∀ h, read h ≠ none := by
  simp [characterization]

theorem nullableColumn (i : Nat) :
    Sound (fun h => some (h.objects i).column) (fun _ => True) true := by
  simp [characterization]

-- Scope visibility and cache resolution are inputs, not consequences of FK validity.
def target (key : Option Nat) (visible : Nat → Bool) (h : Heap) : Option Nat := do
  let k ← key
  if visible k && (h.db k).isSome then some k else none

theorem held (h : Heap) (k : Nat) (visible : Nat → Bool) :
    target (some k) visible h ≠ none ↔ visible k = true ∧ h.db k ≠ none := by
  cases e : h.db k <;> cases v : visible k <;> simp [target,e,v]

theorem enumRead (h : Heap) (i : Nat) (decode : String → Option String) :
    ((h.objects i).column.bind decode) ≠ none ↔
    ∃ x, (h.objects i).column = some x ∧ decode x ≠ none := by
  cases e : (h.objects i).column <;> simp

theorem forwarding (dispatch actual : Heap → Option (Option α)) (T : α → Prop)
    (n : Bool) (same : ∀ h, dispatch h = actual h) (typed : Sound actual T n) :
    Sound dispatch T n := by rw [funext same]; exact typed

theorem bang (lookup : Heap → Option α) :
    Sound (fun h => (lookup h).map some) (fun _ => True) false := by
  intro h v hv
  cases e : lookup h <;> simp [e] at hv
  subst v
  trivial
end RecordHeap.Rules

namespace RecordHeap.Rules
inductive Shape where
  | proxy | records | keys | hash | scalar
  deriving DecidableEq

theorem proxyMismatch : ¬Contains (· = Shape.proxy) false (some .records) := by
  simp [Contains]
theorem writerMismatch : ¬Contains (· = Shape.keys) false (some .records) := by
  simp [Contains]
theorem groupedMismatch : ¬Contains (· = Shape.scalar) true (some .hash) := by
  simp [Contains]
#print axioms characterization
#print axioms forwarding
#print axioms held
#print axioms enumRead
#print axioms proxyMismatch
#print axioms writerMismatch
end RecordHeap.Rules

namespace RecordHeap.Rules
theorem scanMismatch : ¬Contains (fun xs : List (Option Nat) => none ∉ xs)
    false (some [none]) := by simp [Contains]

inductive NumericKind where | duration | decimal
theorem durationMismatch :
    ¬Contains (· = NumericKind.decimal) false (some .duration) := by simp [Contains]
end RecordHeap.Rules

namespace RecordHeap.Rules
-- Project just the result shape. A rollback swallowed by the outer
-- transaction has a normal nil exit, unlike a failed insert raising.
inductive ReplaceExit where
  | copied | sameProxy | failedInsert | canceledCommit

def returned : ReplaceExit → Option (Option Shape)
  | .copied => some (some .records)
  | .sameProxy => some (some .proxy)
  | .failedInsert => none
  | .canceledCommit => some none

def acceptsReplace (proxy nullable : Bool) (e : ReplaceExit) :=
  ∀ x, returned e = some x →
    Contains (fun s => s = .records ∨ (proxy = true ∧ s = .proxy)) nullable x

theorem replaceCondition (proxy nullable : Bool) (e : ReplaceExit) :
    acceptsReplace proxy nullable e ↔
      (e = .sameProxy → proxy = true) ∧ (e = .canceledCommit → nullable = true) := by
  cases e <;> simp [acceptsReplace,returned,Contains]

theorem rolledBack (proxy : Bool) : ¬acceptsReplace proxy false .canceledCommit := by
  simp [replaceCondition]

theorem repaired (proxy : Bool) (e : ReplaceExit)
    (arm : e = .sameProxy → proxy = true) : acceptsReplace proxy true e :=
  (replaceCondition ..).mpr ⟨arm,fun _ => rfl⟩
#print axioms replaceCondition
#print axioms rolledBack
#print axioms repaired
end RecordHeap.Rules
