import Mutation

namespace Mutable.Delivery
open Observer

inductive Timing where
  | immediate | delayed | replay
  deriving DecidableEq

-- For the fixed 1522 templates register false is a, true is b.
-- At registration both refer to the initial object. At most one
-- assignment can rebind a before fire. Copies use the peer's id 3.
structure Plan where
  expr : Nat
  reset : Bool
  pop : Bool
  whenRun : Timing
  count : Nat
  unwrap : Bool
  deriving DecidableEq

def live (p : Plan) := decide (p.expr ∈ [0,2,7,10])
def copy (p : Plan) := decide (p.expr ∈ [4,8,11])
def absent (p : Plan) := decide (p.expr ∈ [5,6])
def nested (p : Plan) := decide (p.expr ∈ [10,11])

def invoked (p : Plan) : Option Nat :=
  if absent p then none else if copy p then some 3
  else if p.whenRun = .replay && p.reset && live p then some 1 else some 0

-- Stage, target identity, remaining container depth, multiplicity.
abbrev Write := Bool × Nat × Nat × Nat
def expected (p : Plan) : Option Write :=
  (invoked p).map fun id =>
    (decide (p.whenRun = .immediate),id,if nested p && !p.unwrap then 1 else 0,p.count)

def producer (p : Plan) : List Op :=
  if p.expr ∈ [2,3,5] then [.edit (decide (p.expr = 3)) (.push (.fresh true))] else []

def mutation (p : Plan) : List Op :=
  if absent p || copy p || (nested p && !p.unwrap) then []
  else List.replicate p.count (.edit (!(p.whenRun == .replay && live p)) (.push .outside))

def ops (p : Plan) :=
  [Op.copy true false] ++
  (if p.whenRun = .replay then [] else producer p) ++
  (if p.whenRun = .immediate then mutation p else []) ++
  (if p.reset then [.alloc false [.fresh true]] else []) ++
  (if p.pop then [.edit false (.pop 1),.edit false (.push (.fresh true))] else []) ++
  (if p.whenRun = .replay then producer p else []) ++
  (if p.whenRun = .immediate then [] else mutation p)

structure Report where
  callId : Option Nat
  write : Option Write
  readId : Nat
  observed : List Tag
  keep : Bool

def validate (closed : Bool) (p : Plan) (r : Report) :=
  closed && decide (p.expr < 12 ∧ 0 < p.count ∧ r.callId = invoked p ∧
    r.write = expected p ∧ r.readId = (if p.reset then 1 else 0) ∧
    r.observed = final (ops p) ∧ r.keep = retain (ops p))

theorem accepted {closed p r} (yes : validate closed p r = true) (keep : r.keep = true) :
    closed = true ∧ r.write = expected p ∧ r.observed ≠ [] ∧
    ∀ x ∈ r.observed, x = Tag.token := by
  obtain ⟨c,h⟩ := Bool.and_eq_true_iff.mp yes
  obtain ⟨_,_,_,e,_,seen,k⟩ := of_decide_eq_true h
  have ok : check [ops p] [ops p] true = true := by simp [check,← k,keep]
  rw [seen]
  exact ⟨c,e,(safe ok (List.mem_singleton.mpr rfl)).2⟩

example : retain (ops ⟨0,true,false,.delayed,1,true⟩) = true ∧
    retain (ops ⟨0,true,false,.replay,1,true⟩) = false := by decide +kernel
example : retain (ops ⟨0,false,true,.immediate,1,true⟩) = true ∧
    retain (ops ⟨0,false,true,.immediate,2,true⟩) = false := by decide +kernel

#print axioms accepted
end Mutable.Delivery
