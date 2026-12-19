import LoopLookup
namespace LoopCleanup
open LoopLookup
inductive Control where
  | next | pending (v : Tag) | exception
  deriving DecidableEq

structure Step where
  candidate : Tag
  extra : Bool
  raises : Bool
  cleanupRaises : Bool

def before (r : Site) (s : Step) : Control :=
  if s.raises then .exception
  else if test r.guard s.candidate s.extra then .pending s.candidate else .next

def after (r : Site) (s : Step) :=
  if s.cleanupRaises then Control.exception else before r s

-- The stream lists candidates for the successive, shortened names.
def scan (r : Site) : List Step → Option Tag
  | [] => some .nil
  | s::ss => match after r s with
    | .next => scan r ss
    | .pending v => some v
    | .exception => none

def execute (r : Site) (xs : List Step) : Option Tag :=
  match scan r xs with
  | some .nil => if r.raises then none else some .nil
  | other => other

def machine (r : Site) : Lookup (List Step) where
  done xs := xs = []
  retry xs ys := ∃ s, xs = s::ys ∧ after r s = .next
  resolve xs v := ∃ s ss, xs = s::ss ∧ after r s = .pending v
  accepts xs v := ∃ s ss, xs = s::ss ∧ test r.guard v s.extra = true
  cleanup xs := ∃ s ss, xs = s::ss ∧ s.cleanupRaises = false

theorem scanSim (h : scan r xs = some v)
    (reach : NormalUnion.Reach (asLoop (machine r)) start xs) :
    NormalUnion.Result (asLoop (machine r)) start v := by
  induction xs with
  | nil =>
    simp [scan] at h
    subst v
    exact .done reach rfl
  | cons s ss ih =>
    cases eq : after r s with
    | exception => simp [scan,eq] at h
    | next =>
      apply ih (by simpa [scan,eq] using h)
      exact .next reach ⟨s,rfl,eq⟩
    | pending t =>
      simp [scan,eq] at h
      subst v
      apply NormalUnion.Result.brk reach
      refine ⟨⟨s,ss,rfl,eq⟩,⟨s,ss,rfl,?_⟩,⟨s,ss,rfl,?_⟩⟩
      all_goals unfold after before at eq; split at eq <;> grind

theorem checked (h : execute r xs = some v) (ok : emit r = some ty) :
    denotes ty v := by
  have summary : scan r xs = some v ∧ (r.raises = true → v ≠ .nil) := by
    unfold execute at h
    cases eq : scan r xs with
    | none => simp [eq] at h
    | some t =>
      cases t <;> cases b : r.raises <;> simp [eq,b] at h <;> simp [h] <;> grind
  refine generated (k := machine r) (start := xs) ?_
    ⟨scanSim summary.1 .init,summary.2⟩ ok
  intro _ _ accepted
  obtain ⟨s,ss,_,tested⟩ := accepted
  exact refineGuard tested

#print axioms checked
end LoopCleanup
