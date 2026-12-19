import Lean.Data.Json
namespace StageAudit

-- An aligned stage transition. The four categories are disjoint.
structure Delta where
  kept : Nat
  lost : Nat
  gained : Nat
  held : Nat

def before (d : Delta) := d.kept + d.lost
def after (d : Delta) := d.kept + d.gained
def total (d : Delta) := d.kept + d.lost + d.gained + d.held

theorem equalNet (x y : Delta) (h : after x + before y = after y + before x) :
    x.gained + y.lost = y.gained + x.lost := by
  unfold before after at h
  omega

-- Same net contribution and denominator do not imply the same losses.
example : ∃ x y : Delta, total x = 1353 ∧ total y = 1353 ∧
    before x = 475 ∧ after x = 509 ∧ before y = 438 ∧ after y = 472 ∧
    x.lost ≠ y.lost := by
  exact ⟨⟨475,0,34,844⟩,⟨437,1,35,880⟩,rfl,rfl,rfl,rfl,rfl,rfl,by decide⟩

theorem aggregate (lost gains changed : Nat)
    (net : 539 + gains = 504 + lost) (diff : lost + gains + changed = 54) :
    lost = 35 + gains ∧ 2*gains + changed = 19 ∧ gains ≤ 9 := by omega

-- Conditional on exact losses, stable canonical keys, and changed
-- counting all other differing records, including held-to-held edits.
example (gains changed : Nat)
    (net : 539 + gains = 504 + 38) (diff : 38 + gains + changed = 54) :
    gains = 3 ∧ changed = 13 := by omega

#print axioms aggregate
end StageAudit
