import Rename

namespace Cycle

-- Slot = (which method, immutable branch flag). Value = outsider tag.
-- The caller may stop or forward to the other method when enabled.
abbrev Node := Bool × Bool
abbrev Inputs := List (Node × Bool)
abbrev Guard := Bool → Bool → Bool
def seed (xs : Inputs) (n : Node) (v : Bool) := (n,v) ∈ xs
def next (n : Node) : Node := (!n.1,n.2)
def edge (g : Guard) (dst src : Node) := g src.1 src.2 = true ∧ dst = next src

inductive AtDepth (xs : Inputs) (g : Guard) : Nat → Node → Bool → Prop where
  | input : (n,v) ∈ xs → AtDepth xs g 0 n v
  | hop : AtDepth xs g k n v → g n.1 n.2 = true → AtDepth xs g (k+1) (next n) v

theorem finitePrefix {xs g n v} : FormalOrigins.Reaches (seed xs) (edge g) n v ↔
    ∃ k, AtDepth xs g k n v := by
  constructor
  · intro h
    induction h with
    | source fact => exact ⟨0, .input fact⟩
    | forward dep _ ih =>
      obtain ⟨k, h⟩ := ih
      obtain ⟨enabled, rfl⟩ := dep
      exact ⟨k+1, .hop h enabled⟩
  · rintro ⟨_, h⟩
    induction h with
    | input fact => exact .source fact
    | hop _ enabled ih => exact .forward ⟨enabled,rfl⟩ ih

-- Explicit four-slot enumeration for executable closed certificates.
def nodes : List Node := [(false,false),(false,true),(true,false),(true,true)]
theorem mem (n : Node) : n ∈ nodes := by
  obtain ⟨a,b⟩ := n
  cases a <;> cases b <;> decide

abbrev Rank := Node → Bool → Nat
def check (xs : Inputs) (g : Guard) (t : Rank) : Bool :=
  nodes.all fun n => [false,true].all fun v =>
    let source := decide ((n,v) ∈ xs)
    let present := decide (t n v ≠ 0)
    let prev := next n
    let incoming := g prev.1 prev.2 && decide (t prev v ≠ 0)
    (!source || present) && (!incoming || present) &&
      (!present || source || (incoming && decide (t prev v < t n v)))

theorem back (n : Node) : next (next n) = n := by
  obtain ⟨a,b⟩ := n
  cases a <;> rfl

theorem closed {xs g t} (ok : check xs g t = true) :
    FormalOrigins.Check (seed xs) (edge g) (fun _ => True) (fun n v => t n v ≠ 0) t := by
  have point (n : Node) (v : Bool) := List.all_eq_true.mp
    (List.all_eq_true.mp ok n (mem n)) v (by cases v <;> decide)
  simp only [Bool.and_eq_true, Bool.or_eq_true, Bool.not_eq_true', decide_eq_true_eq,
    decide_eq_false_iff_not] at point
  refine ⟨fun _ _ _ _ => trivial, ?_, ?_, ?_⟩
  · intro n v _ h
    exact (point n v).1.1.resolve_left (fun neg => neg h)
  · intro n m v _ e present
    obtain ⟨enabled, rfl⟩ := e
    apply (point (next m) v).1.2.resolve_left
    rw [back]
    simp [enabled, present]
  · intro n v _ h
    rcases (point n v).2 with (zero | source) | ⟨⟨enabled, prev⟩, smaller⟩
    · exact False.elim (zero h)
    · exact .inl source
    · exact .inr ⟨next n, ⟨enabled, (back n).symm⟩, prev, smaller⟩

theorem exactCycle {xs g t} (ok : check xs g t = true) (n v) :
    t n v ≠ 0 ↔ ∃ k, AtDepth xs g k n v :=
  (FormalOrigins.exact_origin (closed ok) trivial).trans finitePrefix

end Cycle

namespace Cycle
-- The two methods both recurse when flag=true. There is no global
-- depth bound. The false branch starts with an outsider and stops.
def inputs : Inputs := [((false,true),false), ((false,false),true)]
def enabled : Guard := fun _ flag => flag
def ranks : Rank := fun n v =>
  if n.2 then (if v then 0 else if n.1 then 2 else 1)
  else if v && !n.1 then 1 else 0

theorem valid : check inputs enabled ranks = true := by decide +kernel
theorem unbounded (k : Nat) : AtDepth inputs enabled (2*k) (false,true) false := by
  induction k with
  | zero => exact .input (by decide)
  | succ k ih =>
    rw [Nat.mul_succ]
    exact .hop (.hop ih rfl) rfl

theorem visitOnly {k flag v} (h : AtDepth inputs enabled k (true,flag) v) : v = false := by
  have positive := (exactCycle valid _ _).mpr ⟨k,h⟩
  cases v with
  | false => rfl
  | true => cases flag <;> exact False.elim (positive rfl)

-- Seedless SCCs cannot certify themselves. Dropping a seed or
-- forgetting the false branch is also detected.
example : check [] enabled ranks = false := by decide +kernel
example : check inputs enabled (fun _ _ => 1) = false := by decide +kernel
example : check inputs (fun _ _ => true) ranks = false := by decide +kernel

-- If guard evaluation is not proved, allow both successors. Here
-- enabling all edges lets an outsider reach visit at depth one.
example : AtDepth inputs (fun _ _ => true) 1 (true,false) true :=
  .hop (n := (false,false)) (.input (by decide)) rfl

#print axioms exactCycle
#print axioms unbounded
#print axioms visitOnly
end Cycle

namespace Cycle
-- Extra possible entries and enabled edges permit sound over-approximation.
-- No claim of minimality for the concrete program follows in that case.
theorem upper {actual possible : Inputs} {g broad : Guard} {t : Rank}
    (inputsCovered : ∀ p ∈ actual, p ∈ possible)
    (guardsCovered : ∀ m f, g m f = true → broad m f = true)
    (ok : check possible broad t = true) {k n v} (h : AtDepth actual g k n v) :
    t n v ≠ 0 := by
  apply (exactCycle ok n v).mpr
  refine ⟨k, ?_⟩
  induction h with
  | input h => exact .input (inputsCovered _ h)
  | hop _ enabled ih => exact .hop ih (guardsCovered _ _ enabled)

theorem renameVisit {k flag v n target src dest} {sites : Fin n → Flow.Site}
    (ok : Flow.Safe target src dest sites)
    (choose : Bool → Bool → Fin n)
    (bind : ∀ a, (sites (choose a false)).edited = true)
    (h : AtDepth inputs enabled k (true,flag) v) :
    Flow.new dest (sites (choose flag v)) = some target := by
  have token := visitOnly h
  subst v
  have good := ok.2.2 (choose flag false)
  exact good.1.symm.trans (good.2.1.mp (bind flag))

#print axioms upper
#print axioms renameVisit
end Cycle
