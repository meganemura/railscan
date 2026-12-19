import ScopeLayers
open Layers
namespace Saturation

-- Each number denotes one immutable proposition, including its call-set
-- context. Changing the proposition itself requires a fresh identity.
structure Rule where
  head : Nat
  needs : List Nat
  current : Bool
  deriving Lean.FromJson

def step (rules : List Rule) (old : Nat → Bool) (i : Nat) :=
  old i || rules.any fun r => r.head == i && r.current && r.needs.all old

def stage (rules : List Rule) : Nat → Nat → Bool
  | 0 => fun _ => false
  | n+1 => step rules (stage rules n)

def Closed (rules : List Rule) (P : Nat → Prop) :=
  ∀ r ∈ rules, r.current = true → (∀ j ∈ r.needs, P j) → P r.head

theorem least {P : Nat → Prop} (rulesOK : Closed rules P) :
    ∀ n i, stage rules n i = true → P i := by
  intro n
  induction n with
  | zero => intro i h; cases h
  | succ n ih =>
    intro i h
    simp only [stage,step,Bool.or_eq_true,List.any_eq_true,Bool.and_eq_true,
      beq_iff_eq,List.all_eq_true] at h
    rcases h with prev | ⟨r,mem,⟨eq,active⟩,args⟩
    · exact ih i prev
    · subst i
      exact rulesOK r mem active (fun j hj => ih j (args j hj))

theorem sound {claims : Nat → Claim}
    (rulesOK : Closed rules (fun i => Sound (claims i)))
    (done : stage rules n i = true) : Sound (claims i) :=
  least rulesOK n i done

def fixed (rules : List Rule) (n : Nat) :=
  rules.all fun r => stage rules (n+1) r.head == stage rules n r.head

theorem complete (stop : fixed rules n = true) :
    Closed rules (fun i => stage rules n i = true) := by
  intro r mem active args
  have h := beq_iff_eq.mp (List.all_eq_true.mp stop r mem)
  rw [← h]
  simp only [stage,step,Bool.or_eq_true,List.any_eq_true,Bool.and_eq_true,
    beq_iff_eq,List.all_eq_true]
  exact Or.inr ⟨r,mem,⟨rfl,active⟩,args⟩

theorem exactLeast (stop : fixed rules n = true) :
    stage rules n i = true ↔ ∀ P, Closed rules P → P i :=
  ⟨fun h _ closed => least closed n i h,fun h => h _ (complete stop)⟩

-- Applied after rebuilding from bottom. No retained cache is trusted.
theorem unsupported {cycle : List Nat} {rules : List Rule} (inside : i ∈ cycle)
    (noSeed : ∀ r ∈ rules, r.current = true → r.head ∈ cycle →
      ∃ j ∈ r.needs, j ∈ cycle) : stage rules n i = false := by
  apply Bool.eq_false_iff.mpr
  intro derived
  refine least (P:=fun j => j ∉ cycle) ?_ n i derived inside
  intro r mem active prev back
  obtain ⟨j,hj,inCycle⟩ := noSeed r mem active back
  exact prev j hj inCycle
#print axioms sound
#print axioms exactLeast
#print axioms unsupported
end Saturation

namespace Saturation
-- A producer may choose any worklist order. Each positive conclusion must
-- point to a live rule with strictly earlier premises.
abbrev Trace := List Nat
def order (rules : List Rule) : Trace → Trace → Bool
  | _,[] => true
  | seen,i::rest =>
    (rules.any fun r => r.head == i && r.current &&
      r.needs.all fun k => seen.contains k) && order rules (i::seen) rest

def validate (rules : List Rule) (xs : Trace) :=
  order rules [] xs && rules.all fun r =>
    !(r.current && r.needs.all fun k => xs.contains k) || xs.contains r.head

theorem traceBound {P : Nat → Prop} (closed : Closed rules P)
    (seed : ∀ j ∈ seen, P j) (ok : order rules seen xs = true) : ∀ j ∈ xs, P j := by
  induction xs generalizing seen with
  | nil => simp
  | cons i rest ih =>
    simp only [order,Bool.and_eq_true,List.any_eq_true,beq_iff_eq,List.all_eq_true,
      List.contains_iff_mem] at ok
    obtain ⟨⟨r,mem,⟨eq,live⟩,args⟩,tail⟩ := ok
    subst i
    have h := closed r mem live (fun j hj => seed j (args j hj))
    have both : ∀ j ∈ r.head::seen, P j := by
      intro j hj
      rcases List.mem_cons.mp hj with rfl|e
      · exact h
      · exact seed _ e
    intro j hj
    rcases List.mem_cons.mp hj with rfl|e
    · exact h
    · exact ih both tail _ e

theorem traceExact (ok : validate rules xs = true) :
    i ∈ xs ↔ ∀ P, Closed rules P → P i := by
  obtain ⟨ordered,maximal⟩ := Bool.and_eq_true_iff.mp ok
  constructor
  · intro hin P closed
    exact traceBound closed (by simp) ordered i hin
  · intro h
    apply h (fun j => j ∈ xs)
    intro r mem live args
    have yes : r.needs.all (fun k => xs.contains k) = true :=
      List.all_eq_true.mpr fun j hj => List.contains_iff_mem.mpr (args j hj)
    have test := List.all_eq_true.mp maximal r mem
    simp only [live,yes,Bool.and_self,Bool.not_true,Bool.false_or] at test
    exact List.contains_iff_mem.mp test
#print axioms traceExact
end Saturation

structure Sample where
  rules : List Saturation.Rule
  trace : List Nat
  deriving Lean.FromJson

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Sample))
  IO.println (Lean.toJson (cases.map fun s => Saturation.validate s.rules s.trace)).compress
