import Body
open Body
namespace Audit

abbrev TypeSet := V → Prop

-- Per-rule obligations. Runtime events, enumerated alternatives, inferred
-- component types and target RBS denotations have separate interpretations.
inductive Kind where | entry | state | exit | dispatch

structure Facts where
  calls : Nat → V → Prop
  writes : Nat → V → Prop
  exits : Nat → V → Prop
  sends : Nat → V → Prop
  sites : List Nat
  component : Nat → TypeSet
  result : TypeSet

def events (f : Facts) : Kind → Nat → V → Prop
  | .entry => f.calls
  | .state => f.writes
  | .exit => f.exits
  | .dispatch => f.sends

structure Premise (f : Facts) (k : Kind) : Prop where
  coverage : ∀ i v, events f k i v → i ∈ f.sites
  accurate : ∀ i v, i ∈ f.sites → events f k i v → f.component i v
  subtype : ∀ i ∈ f.sites, ∀ v, f.component i v → f.result v

theorem covered {f k} (p : Premise f k) {i v} (h : events f k i v) :
    f.result v :=
  p.subtype i (p.coverage i v h) v (p.accurate i v (p.coverage i v h) h)

theorem bodyExit {f w n body s v t} (p : Premise f .exit)
    (project : ∀ value state, Allows w n body s (.normal value) state →
      ∃ i, f.exits i value)
    (ok : Allows w n body s (.normal v) t) : f.result v := by
  obtain ⟨i,h⟩ := project v t ok
  exact covered p (i := i) h

-- Empty ** contributes no positional argument. Nonempty ** contributes
-- one Hash if the callee declares no keyword parameters.
def possible (n : Nat) (hasPair spread : Bool) (arity : Nat) :=
  (hasPair = false ∧ arity = n) ∨ ((hasPair || spread) = true ∧ arity = n+1)

theorem keywordCover (n : Nat) (known spread : Bool) (extra : List V)
    (faithful : spread = false → extra = []) :
    possible n known spread (if known || !extra.isEmpty then n+1 else n) := by
  cases known <;> cases spread <;> cases extra <;> simp_all [possible]

theorem oldMiss (n : Nat) : n ≠ n+1 := by omega

inductive Halt where | continues | raises
def initialized (assigned : Bool) (halt : Halt) :=
  assigned = true ∨ halt = .raises

theorem mustWrite (a : Bool) (h : Halt) (ok : initialized a h)
    (normal : h = .continues) : a = true := by
  simp [initialized,normal] at ok
  exact ok

inductive Commit where | saved | absorbed | raised
def saveResult : Commit → Option V
  | .saved => some (.bool true)
  | .absorbed => some .null
  | .raised => none

theorem saveBound (c : Commit) :
    (∀ v, saveResult c = some v → v = .bool true) ↔ c ≠ .absorbed := by
  cases c <;> simp [saveResult]

theorem wrongScope : ¬(∀ x : V, truthy x = true → ∃ id, x = .obj id) := by
  intro h
  obtain ⟨_,hx⟩ := h (.num 7) rfl
  cases hx

theorem identityWrite (v : V) (T : TypeSet) (hv : T v) (actual : V)
    (direct : actual = v) : T actual := direct.symm ▸ hv

#print axioms covered
#print axioms bodyExit
#print axioms keywordCover
#print axioms mustWrite
#print axioms saveBound
#print axioms wrongScope
#print axioms identityWrite
end Audit

namespace Audit

def update (heap : Nat → V) (writer : Nat) (v : V) :=
  fun receiver => if receiver = writer then v else heap receiver

theorem keepRead (h : Nat → V) (r w : Nat) (v : V)
    (separate : r ≠ w) : update h w v r = h r := by
  simp [update,separate]

theorem aliasLoss (h : Nat → V) (r w : Nat) (same : r = w)
    (held : h r ≠ .null) : update h w .null r ≠ h r := by
  simpa [update,same] using (show V.null ≠ h r from Ne.symm held)

theorem viewWrite (exits : Nat → Prop) (performed wrote : Nat → Prop)
    (checked : ∀ i, exits i → performed i ∨ wrote i)
    (i : Nat) (normal : exits i) (implicitRender : ¬ performed i) :
    wrote i := (checked i normal).resolve_left implicitRender

def blockOK (known : Option Bool) (observed : Bool) :=
  known = none ∨ known = some observed

theorem blockPass (actual : Bool) : blockOK none actual :=
  Or.inl rfl

#print axioms keepRead
#print axioms aliasLoss
#print axioms viewWrite
#print axioms blockPass
#print axioms oldMiss
end Audit

namespace Audit
structure BodyKey where
  allowed : List Nat
  active : Bool
  digest : Option Nat

def stands (b : BodyKey) : Prop :=
  b.active = true ∧ ∃ d, b.digest = some d ∧ d ∈ b.allowed

theorem displaced (b : BodyKey) (h : b.active = false) : ¬ stands b := by
  simp [stands,h]

theorem changed (b : BodyKey) (d : Nat) (h : b.digest = some d)
    (fresh : d ∉ b.allowed) : ¬ stands b := by
  simp [stands,h,fresh]

#print axioms displaced
#print axioms changed
end Audit

namespace Audit
def safeAssignment (receiver rhs : V) :=
  match receiver with
  | .null => V.null
  | _ => rhs

theorem safeBound (receiver rhs : V) (T : TypeSet) (rhsOK : T rhs) :
    T (safeAssignment receiver rhs) ∨ safeAssignment receiver rhs = .null := by
  cases receiver <;> simp [safeAssignment,rhsOK]

theorem safeMiss : safeAssignment .null (.str "s") ≠ .str "s" := by
  simp [safeAssignment]

#print axioms safeBound
#print axioms safeMiss
end Audit
