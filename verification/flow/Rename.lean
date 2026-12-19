import Flow
namespace Flow

-- A snapshot contains the ordinary lookup chain in search order.
-- none in a matched entry is a lookup barrier. Definition identifiers
-- are stable across the edit, including the renamed definition.
abbrev Chain := List (String × Option Nat)
def lookup (name : String) : Chain → Option Nat
  | [] => none
  | (key, id) :: rest => if key = name then id else lookup name rest

structure Site where
  before : Chain
  after : Chain
  name : String
  edited : Bool

def old (s : Site) := lookup s.name s.before
def new (dest : String) (s : Site) :=
  lookup (if s.edited then dest else s.name) s.after

-- Unedited calls (including pre-existing sends of the destination)
-- must keep their resolution. Every target call must be edited.
def Good (target : Nat) (src dest : String) (s : Site) : Prop :=
  old s = new dest s ∧
  (s.edited = true ↔ old s = some target) ∧
  (s.edited = true → s.name = src ∧ lookup dest s.before = none)
instance (target src dest s) : Decidable (Good target src dest s) := by
  unfold Good
  infer_instance

-- Affected observations only. Identity of a definition must preserve
-- its observable behavior, including exceptions and state transitions.
def Safe {n : Nat} (target : Nat) (src dest : String) (sites : Fin n → Site) : Prop :=
  src ≠ dest ∧ (∃ i, (sites i).edited = true) ∧ ∀ i, Good target src dest (sites i)
instance {n : Nat} (target src dest) (sites : Fin n → Site) :
    Decidable (Safe target src dest sites) := by unfold Safe; infer_instance

theorem unchanged {n target src dest} {sites : Fin n → Site}
    (ok : Safe target src dest sites) (events : List (Fin n)) :
    events.map (fun i => old (sites i)) = events.map (fun i => new dest (sites i)) := by
  induction events with
  | nil => rfl
  | cons i _ ih => simp only [List.map_cons, (ok.2.2 i).1, ih]

-- The invocation proof specializes the receiver. The dispatch proof
-- independently checks actual lookup on every covered Token receiver.
theorem stamp {xs t n target src dest} {sites : Fin n → Site}
    (typed : Unique xs t) (edit : Safe target src dest sites)
    (site : Bool → Bool → Fin n)
    (bound : ∀ a, (sites (site a false)).edited = true)
    {a v} (called : Call xs (carry a) v) :
    old (sites (site a v)) = some target ∧ new dest (sites (site a v)) = some target := by
  have tok := tokenOnly typed called
  subst v
  have good := edit.2.2 (site a false)
  have hit := good.2.1.mp (bound a)
  exact ⟨hit, good.1.symm.trans hit⟩

-- The next event may depend on earlier results. The step function
-- must be name-insensitive and shared across revisions.
def replay {n : Nat} {S : Type} (choose : S → Option (Fin n))
    (step : S → Option Nat → S) (dispatch : Fin n → Option Nat) : Nat → S → S
  | 0, x => x
  | fuel + 1, x => match choose x with
    | none => x
    | some i => replay choose step dispatch fuel (step x (dispatch i))

theorem simulation {n target src dest} {sites : Fin n → Site}
    (ok : Safe target src dest sites) {S : Type}
    (choose : S → Option (Fin n)) (step : S → Option Nat → S) (fuel : Nat) (x : S) :
    replay choose step (fun i => old (sites i)) fuel x =
      replay choose step (fun i => new dest (sites i)) fuel x := by
  induction fuel generalizing x with
  | zero => rfl
  | succ _ ih =>
    simp only [replay]
    cases choose x with
    | none => rfl
    | some i => simp only [(ok.2.2 i).1, ih]

#print axioms unchanged
#print axioms stamp
#print axioms simulation
end Flow
