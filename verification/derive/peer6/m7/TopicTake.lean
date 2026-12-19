import Lean.Data.Json
namespace TopicTake

abbrev Ref := Option Nat

-- Missing Topic is allowed even with a non-null foreign key.
inductive Subhead : Ref → Bool → Prop
  | missing : Subhead none false
  | found (id : Nat) (different : Bool) : Subhead (some id) different

-- A normal stories call requires an actual Topic instance.
inductive Entry : Ref → Prop
  | mergeHeadline : Subhead before false → Entry (some queried)
  | mergeOther : Subhead before true → Entry before
  | unmerge : Subhead before true → Entry before

theorem guarded (entry : Entry observed) : observed ≠ none := by
  cases entry with
  | mergeHeadline => simp
  | mergeOther h | unmerge h => cases h; simp

variable {S : Type}
inductive Intervening (step : S → S → Prop) : S → S → Prop
  | refl : Intervening step s s
  | more : Intervening step s t → step t u → Intervening step s u

-- The saved local is the original value. After this read even the
-- association itself can be reassigned. Only ordinary cleanup returns.
inductive Take (topic : S → Ref) (work clean : S → S → Prop) : S → Ref → S → Prop
  | normal : work s u → clean u t → Take topic work clean s (topic s) t

theorem preserved {topic : S → Ref} (entry : Entry (topic s))
    (stable : ∀ i j, step i j → topic i ≠ none → topic j ≠ none)
    (path : Intervening step s t) : topic t ≠ none := by
  induction path with
  | refl => exact guarded entry
  | more _ h ih => exact stable _ _ h ih

theorem result {topic : S → Ref} (entry : Entry (topic s))
    (stable : ∀ i j, step i j → topic i ≠ none → topic j ≠ none)
    (path : Intervening step s t)
    (call : Take topic work clean t v u) : ∃ id, v = some id := by
  have h := preserved entry stable path
  cases call
  cases he : topic t with
  | none => contradiction
  | some id => exact ⟨id,rfl⟩

example : Take id (fun _ _ => True) (fun _ _ => True) none none (some 1) :=
  .normal (u := none) trivial trivial

#print axioms result
end TopicTake

namespace TopicTake

inductive Op where
  | requirePresent
  | nonNil
  | unchanged
  | unknown
  deriving Lean.FromJson

inductive Effect : Op → Ref → Ref → Prop
  | guard : Effect .requirePresent (some target) (some target)
  | install : Effect .nonNil before (some target)
  | keep : Effect .unchanged r r
  | any : Effect .unknown r s

inductive Trace : List Op → Ref → Ref → Prop
  | done : Trace [] r r
  | step : Effect op r s → Trace ops s t → Trace (op::ops) r t

def update (b : Bool) : Op → Bool
  | .requirePresent | .nonNil => true
  | .unchanged => b
  | .unknown => false

theorem track (run : Trace ops r t) (init : b = true → r ≠ none) :
    ops.foldl update b = true → t ≠ none := by
  induction run generalizing b with
  | done => exact init
  | step h _ ih =>
    apply ih
    cases h <;> simp [update]
    exact init

def refineCall (arms : List (List Op)) :=
  !arms.isEmpty && arms.all (fun ops => ops.foldl update false)

theorem atCall {topic : S → Ref}
    (accepted : refineCall arms = true)
    (covered : ops ∈ arms)
    (run : Trace ops r (topic s))
    (call : Take topic work clean s v t) : v ≠ none := by
  have good := List.all_eq_true.mp (Bool.and_eq_true _ _ |>.mp accepted).2 ops covered
  cases call
  exact track run (by simp) good

structure Site where
  status : String
  targets : List String
  result : String
  arms : List (List Op)
  deriving Lean.FromJson

def check (s : Site) :=
  s.status == "typed" && s.targets == ["::Topic#take"] &&
  s.result == "(::Topic | nil)" && refineCall s.arms
#print axioms atCall
end TopicTake

def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse data >>= Lean.fromJson? (α := List TopicTake.Site))
  IO.println (Lean.toJson (rows.map TopicTake.check)).compress
