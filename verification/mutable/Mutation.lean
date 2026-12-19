import Setup
import ArrayGap
import EachSuffix

namespace Mutable
open Observer Sigfactory Yield.Setup

-- A class annotation requires independently ordinary construction and
-- dispatch. Allocation alone carries no nominal compatibility evidence.
inductive Origin where
  | fresh (sameClass : Bool)
  | outside | null | falsity
  deriving DecidableEq

def tag : Origin → Tag
  | .fresh true => .token
  | .null => .nilValue
  | .falsity => .falseValue
  | _ => .external

theorem nominal (x : Origin) : tag x = .token ↔ x = .fresh true := by
  cases x with
  | fresh b => cases b <;> simp [tag]
  | _ => simp [tag]

-- Nonnegative offsets refer to the array after argument evaluation.
-- Use splice for normalized fill, insert, slice and indexed assignment.
inductive Edit where
  | splice (start count : Nat) (items : List Origin)
  | push (v : Origin)
  | replace (items : List Origin)
  | pop (count : Nat)
  | deleteAt (index : Nat)
  deriving DecidableEq

structure Span where
  start : Nat
  removed : Nat
  values : List Tag

def span (n : Nat) : Edit → Span
  | .splice i k xs => ⟨i,k,xs.map tag⟩
  | .push x => ⟨n,0,[tag x]⟩
  | .replace xs => ⟨0,n,xs.map tag⟩
  | .pop k => ⟨n-k,k,[]⟩
  | .deleteAt i => ⟨min i n,1,[]⟩

def applyEdit (a : List Tag) (e : Edit) :=
  let s := span a.length e
  ArrayGap.splice Tag.nilValue a s.start s.removed s.values

-- Compute a history bound separately from the ordered final state.
def added (n : Nat) (e : Edit) :=
  let s := span n e
  if n < s.start then Tag.nilValue :: s.values else s.values

theorem editBound {a e v} (h : v ∈ applyEdit a e) :
    v ∈ a ∨ v ∈ added a.length e := by
  let s := span a.length e
  have base : ∀ x ∈ a, x ∈ a ∨ x ∈ s.values := fun _ hx => .inl hx
  have writes : ∀ x ∈ s.values, x ∈ a ∨ x ∈ s.values := fun _ hx => .inr hx
  rcases ArrayGap.member (start := s.start) (removed := s.removed)
      (missing := Tag.nilValue) base writes v h with (old|new) | ⟨rfl,gap⟩
  · exact .inl old
  · right
    change v ∈ (if a.length < s.start then Tag.nilValue :: s.values else s.values)
    split
    · exact List.mem_cons_of_mem _ new
    · exact new
  · right
    simp [added, show a.length < (span a.length e).start from gap]

inductive Op where
  | copy (dst src : Bool)
  | swap
  | alloc (dst : Bool) (items : List Origin)
  | edit (dst : Bool) (e : Edit)
  | ifLength (test : Bool) (n : Nat) (dst : Bool) (e : Edit)
  | barrier
  deriving DecidableEq

def change (s : Store) (dst : Bool) (e : Edit) : Store :=
  {s with heap := fun i =>
    if i = s.env dst then applyEdit (s.heap i) e else s.heap i}

def step (s : Store) : Op → Store
  | .copy d r => applyCmd s (.copy d r)
  | .swap => {s with env := fun x => s.env (!x)}
  | .alloc d xs => applyCmd s (.alloc d (xs.map tag))
  | .edit d e => change s d e
  | .ifLength x n d e => if (s.heap (s.env x)).length = n then change s d e else s
  | .barrier => s

def writes (s : Store) : Op → List Tag
  | .alloc _ xs => xs.map tag
  | .edit d e => added (s.heap (s.env d)).length e
  | .ifLength x n d e =>
    if (s.heap (s.env x)).length = n then added (s.heap (s.env d)).length e else []
  | _ => []

theorem changed {s d e i v} (h : v ∈ (change s d e).heap i) :
    v ∈ s.heap i ∨ v ∈ added (s.heap (s.env d)).length e := by
  simp only [change] at h
  split at h
  · subst i; exact editBound h
  · exact .inl h

theorem one {s op i v} (h : v ∈ (step s op).heap i) :
    v ∈ s.heap i ∨ v ∈ writes s op := by
  cases op with
  | alloc d xs =>
    simp only [step, applyCmd] at h
    split at h
    · exact .inr h
    · exact .inl h
  | edit d e => exact changed h
  | ifLength x n d e =>
    simp only [step] at h
    simp only [writes]
    split <;> rename_i eq <;> simp only [eq, ↓reduceIte] at h
    · exact changed h
    · exact .inl h
  | _ => exact .inl h

def history : Store → List Op → List Tag
  | _, [] => []
  | s, op :: rest => writes s op ++ history (step s op) rest

theorem composed {s : Store} {ops : List Op} {i v}
    (h : v ∈ (ops.foldl step s).heap i) :
    v ∈ s.heap i ∨ v ∈ history s ops := by
  induction ops generalizing s with
  | nil => exact .inl h
  | cons op rest ih =>
    rcases ih (s := step s op) h with here | later
    · rcases one here with old | new
      · exact .inl old
      · exact .inr (List.mem_append_left _ new)
    · exact .inr (List.mem_append_right _ later)

#print axioms nominal
#print axioms composed
end Mutable

namespace Mutable
open Observer Yield.Setup

-- The finite certificate concerns the final receiver at block entry.
-- No unknown transition may yield an acceptance, even after a reset.
def start := init [.token] []
def final (ops : List Op) : List Tag :=
  let s := ops.foldl step start
  s.heap (s.env false)

def retain (ops : List Op) : Bool :=
  decide (Op.barrier ∉ ops) && !(final ops).isEmpty &&
    (final ops).all (fun v => decide (v = Tag.token))

def verifies (paths : List (List Op)) (reported : Bool) :=
  decide (paths ≠ [] ∧ reported = paths.all retain)

def check (required proposed : List (List Op)) (reported : Bool) :=
  decide (required ≠ [] ∧ required = proposed) &&
  decide (reported = proposed.all retain)

theorem safe {paths submitted} (ok : check paths submitted true = true)
    {ops} (path : ops ∈ paths) :
    Op.barrier ∉ ops ∧ (final ops ≠ []) ∧ ∀ v ∈ final ops, v = .token := by
  obtain ⟨head, result⟩ := Bool.and_eq_true_iff.mp ok
  obtain ⟨_,rfl⟩ := of_decide_eq_true head
  have all := (of_decide_eq_true result).symm
  obtain ⟨gate, values⟩ := Bool.and_eq_true_iff.mp (List.all_eq_true.mp all ops path)
  obtain ⟨closed, live⟩ := Bool.and_eq_true_iff.mp gate
  refine ⟨of_decide_eq_true closed, ?_, fun v h => of_decide_eq_true (List.all_eq_true.mp values v h)⟩
  intro empty
  simp [empty] at live

theorem fromDecision {paths reported} (ok : verifies paths reported = true) :
    check paths paths reported = true := by
  obtain ⟨ne, decision⟩ := of_decide_eq_true ok
  exact Bool.and_eq_true_iff.mpr ⟨decide_eq_true ⟨ne,rfl⟩,decide_eq_true decision⟩

theorem withdraw {paths submitted ops v}
    (path : ops ∈ paths) (found : v ∈ final ops) (bad : v ≠ .token) :
    check paths submitted true = false := by
  cases h : check paths submitted true with
  | false => rfl
  | true => exact False.elim (bad ((safe h path).2.2 v found))

theorem rename {paths submitted n id src dest} {sites : Fin n → Flow.Site}
    (ok : check paths submitted true = true)
    {ops v} (path : ops ∈ paths) (found : v ∈ final ops)
    (edits : Flow.Safe id src dest sites) (loc : Tag → Fin n)
    (bound : (sites (loc .token)).edited = true) :
    Flow.old (sites (loc v)) = some id ∧ Flow.new dest (sites (loc v)) = some id := by
  have value := (safe ok path).2.2 v found
  subst v
  have good := edits.2.2 (loc .token)
  have hit := good.2.1.mp bound
  exact ⟨hit,good.1.symm.trans hit⟩

-- A write that introduces a hole is not equivalent to appending.
example : retain [.edit false (.splice 2 1 [.fresh true])] = false := by decide +kernel
example : retain [.edit false (.splice 2 1 [.fresh true]), .edit false (.deleteAt 1)] = true :=
  by decide +kernel
example : retain [.edit false (.push .outside), .edit false (.pop 1)] = true := by decide +kernel
example : retain [.edit false (.push (.fresh false))] = false := by decide +kernel
example : retain [.barrier, .edit false (.replace [.fresh true])] = false := by decide +kernel
#print axioms safe
#print axioms withdraw
#print axioms rename
end Mutable
