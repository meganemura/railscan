import Audit
open Body
namespace Audit.Effects

-- A shadowing method changes the effective implementation, even if the
-- body of the method inherited before installation stays identical.
abbrev Lookup := Nat → Nat → V
def install (old : Lookup) (host selector : Nat) (result : V) : Lookup :=
  fun h s => if h = host ∧ s = selector then result else old h s

theorem transfer (old : Lookup) (host selector h s : Nat) (v : V) (T : TypeSet)
    (prior : T (old h s)) (recheck : h = host → s = selector → T v) :
    T (install old host selector v h s) := by
  unfold install
  split
  · rename_i hit
    exact recheck hit.1 hit.2
  · exact prior

theorem shadowMiss (old : Lookup) (h s : Nat) :
    ¬ ∃ b, install old h s (.str "changed") h s = .bool b := by
  simp [install]

abbrev Heap := Nat → List V
def push (heap : Heap) (receiver : Nat) (v : V) : Heap :=
  fun i => if i = receiver then heap i ++ [v] else heap i

def tapPush (heap : Heap) (receiver : Nat) (v : V) :=
  (receiver, push heap receiver v)

theorem tapLast (heap : Heap) (receiver : Nat) (v : V) :
    let out := tapPush heap receiver v
    (out.2 out.1).getLast? = some v := by
  simp [tapPush,push]

theorem tapPreserves (heap : Heap) (reader aliasId : Nat) (v : V) (T : TypeSet)
    (base : ∀ a ∈ heap reader, T a) :
    (∀ a ∈ (tapPush heap aliasId v).2 reader, T a) ↔
      (reader = aliasId → T v) := by
  by_cases h : reader = aliasId
  · subst aliasId
    simp [tapPush,push]
    constructor
    · intro all
      exact all v (Or.inr rfl)
    · intro ok a ha
      rcases ha with mem | rfl
      · exact base a mem
      · exact ok
  · simp [tapPush,push,h]
    exact base

#print axioms transfer
#print axioms shadowMiss
#print axioms tapLast
#print axioms tapPreserves
end Audit.Effects

namespace Audit.Effects
abbrev Target := Nat × Nat

def reviewed (chain : List Target) (hit : Target) := hit ∈ chain

theorem ownerAlone : (1 : Nat) ∈ ([(1, 2)] : List Target).map Prod.fst ∧
    ¬ reviewed [(1,2)] (1,3) := by simp [reviewed]

theorem checkedLookup (chain : List Target) (hit : Target)
    (result : Target → V) (T : TypeSet)
    (known : ∀ p ∈ chain, T (result p))
    (resolved : reviewed chain hit) : T (result hit) :=
  known hit resolved

#print axioms ownerAlone
#print axioms checkedLookup
end Audit.Effects
