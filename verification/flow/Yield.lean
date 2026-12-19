import Observer
namespace Yield
open Observer

-- Local aliases are already resolved to object identities. A heap
-- contains append-only arrays. The observed target is a fixed identity.
abbrev Heap := Nat → List Tag
abbrev Floor := Nat → Nat
structure Push where
  dst : Nat
  value : Tag
  guard : Option (Nat × Nat)

def enabled (h : Heap) (a : Push) : Bool :=
  match a.guard with
  | none => true
  | some (i,n) => decide ((h i).length = n)

def step (h : Heap) (a : Push) : Heap := fun i =>
  if i = a.dst ∧ enabled h a = true then h i ++ [a.value] else h i

def run : List Push → Heap → Heap
  | [], h => h
  | a :: as, h => run as (step h a)

def bounded (f : Floor) (h : Heap) := ∀ i, f i ≤ (h i).length
def clean (target : Nat) (h : Heap) := ∀ v ∈ h target, v = .token

def bump (f : Floor) (a : Push) : Floor := fun i =>
  if i = a.dst ∧ a.guard = none then f i + 1 else f i

def impossible (f : Floor) (a : Push) : Bool :=
  match a.guard with
  | none => false
  | some (i,n) => decide (n < f i)

def check (target : Nat) : List Push → Floor → Bool
  | [], _ => true
  | a :: as, f =>
    (decide (a.dst ≠ target ∨ a.value = .token) || impossible f a) &&
    check target as (bump f a)

theorem update {h f} (hb : bounded f h) (a : Push) : bounded (bump f a) (step h a) := by
  intro i
  have hi := hb i
  unfold bump step
  split
  · rename_i hit
    have yes : enabled h a = true := by simp [enabled, hit.2]
    rw [ite_eq_left (And.intro hit.1 yes), List.length_append]
    exact Nat.succ_le_succ hi
  · split
    · rw [List.length_append]; exact Nat.le_trans hi (Nat.le_add_right _ _)
    · exact hi

theorem blocked {h f} (hb : bounded f h) (a : Push)
    (bad : impossible f a = true) : enabled h a = false := by
  unfold impossible at bad
  unfold enabled
  cases eq : a.guard with
  | none => rw [eq] at bad; cases bad
  | some pair =>
    obtain ⟨i,n⟩ := pair
    rw [eq] at bad
    have lt : n < f i := of_decide_eq_true bad
    exact decide_eq_false (Nat.ne_of_gt (Nat.lt_of_lt_of_le lt (hb i)))

theorem invariant {target as f h}
    (ok : check target as f = true) (hb : bounded f h) (hc : clean target h) :
    bounded f (run as h) ∧ clean target (run as h) := by
  induction as generalizing f h with
  | nil => exact ⟨hb,hc⟩
  | cons a as ih =>
    obtain ⟨allowed, tail⟩ := Bool.and_eq_true_iff.mp ok
    have next : clean target (step h a) := by
      intro v hv
      unfold step at hv
      split at hv
      · rename_i change
        rcases List.mem_append.mp hv with old | added
        · exact hc v old
        obtain rfl := List.mem_singleton.mp added
        rcases Bool.or_eq_true_iff.mp allowed with good | dead
        · exact (of_decide_eq_true good).resolve_left (fun ne => ne change.1.symm)
        · exact Bool.noConfusion ((blocked hb a dead).symm.trans change.2)
      · exact hc v hv
    obtain ⟨bound, safe⟩ := ih tail (update hb a) next
    refine ⟨?_,safe⟩
    intro i
    apply Nat.le_trans _ (bound i)
    unfold bump
    split <;> simp

-- A send may observe any iteration reached after an arbitrary finite
-- number of prior bodies, including appends after previous sends.
inductive Seen (target : Nat) (body : List Push) : Heap → Nat → Tag → Prop where
  | here : (h target)[i]? = some v → Seen target body h i v
  | later : (h target)[i]? = some old →
      Seen target body (run body h) (i+1) v → Seen target body h i v

theorem everyYield {target body f h i v} (ok : check target body f = true)
    (hb : bounded f h) (hc : clean target h) (observed : Seen target body h i v) :
    v = .token := by
  induction observed with
  | here found => exact hc _ (List.mem_of_getElem? found)
  | later _ _ ih =>
    obtain ⟨b,c⟩ := invariant ok hb hc
    exact ih b c

#print axioms everyYield
end Yield

namespace Yield
open Observer
-- All allocation ids in this generated family denote distinct
-- single-Token arrays. Rebinding allocates an unused id.
def initial : Heap := fun _ => [.token]
def floor0 : Floor := fun _ => 1

def prepare (target : Nat) (before : Option Push) (body : List Push) :=
  match before with
  | none => check target body floor0
  | some a => check target [a] floor0 && check target body (bump floor0 a)

def boot (before : Option Push) := before.elim initial (step initial)

theorem prepared {target before body v} (ok : prepare target before body = true)
    (seen : Seen target body (boot before) 0 v) : v = .token := by
  have b : bounded floor0 initial := fun _ => Nat.le_refl _
  have c : clean target initial := fun _ h => List.mem_singleton.mp h
  cases before with
  | none => exact everyYield ok b c seen
  | some a =>
    obtain ⟨prefixOk,bodyOk⟩ := Bool.and_eq_true_iff.mp ok
    exact everyYield bodyOk (update b a) (invariant prefixOk b c).2 seen

theorem stableEdit {n target before body v id src dest} {sites : Fin n → Flow.Site}
    (ok : prepare target before body = true)
    (seen : Seen target body (boot before) 0 v)
    (edit : Flow.Safe id src dest sites)
    (loc : Tag → Fin n) (bind : (sites (loc .token)).edited = true) :
    Flow.old (sites (loc v)) = some id ∧ Flow.new dest (sites (loc v)) = some id := by
  have eq := prepared ok seen
  subst v
  have good := edit.2.2 (loc .token)
  have hit := good.2.1.mp bind
  exact ⟨hit,good.1.symm.trans hit⟩

def appendOther : Push := ⟨0,.external,some (0,1)⟩
example : Seen 0 [appendOther] initial 0 .external :=
  .later (old := .token) rfl (.here rfl)
example : prepare 0 none [appendOther] = false := by decide +kernel
example : prepare 0 (some ⟨0,.token,none⟩) [appendOther] = true := by decide +kernel
example : prepare 1 none [appendOther] = true := by decide +kernel
-- An unconditional append in the loop can increase the length floor
-- for the next guard but cannot erase an earlier bad element.
example : prepare 0 none [⟨0,.token,none⟩,appendOther] = true := by decide +kernel
example : prepare 0 none [appendOther,⟨0,.token,none⟩] = false := by decide +kernel

#print axioms prepared
#print axioms stableEdit
end Yield
