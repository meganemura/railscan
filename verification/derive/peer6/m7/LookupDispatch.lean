import LoopLookup
namespace LookupDispatch
open LoopLookup

-- Repeated reads may produce different values even within a single call.
def doubleRead (r : Site) (tested returned : Tag) (extra : Bool) :=
  if test r.guard tested extra then returned else .nil

theorem payload {r : Site} (ok : emit r = some ty) (h : passes r.guard v) :
    denotes ty v := by
  unfold emit at ok
  cases eq : r.raises <;> simp [eq] at ok <;>
    rcases ok with ⟨g|g,rfl⟩ <;> simp [passes,g] at h <;> simp [denotes,g,h]

theorem twice {r : Site} (ok : emit r = some ty)
    (stable : passes r.guard tested → passes r.guard returned)
    (post : r.raises = true → doubleRead r tested returned extra ≠ .nil) :
    denotes ty (doubleRead r tested returned extra) := by
  unfold doubleRead at *
  split
  · rename_i yes
    exact payload ok (stable (refineGuard yes))
  · rename_i no
    have eq : r.raises = false := by cases h : r.raises <;> simp_all
    unfold emit at ok
    simp [eq] at ok
    rcases ok with ⟨g|g,rfl⟩ <;> simp [denotes,g]

def helper : Site := ⟨"Helper","lookup","Module",false⟩

example : emit helper = some "::Module?" ∧
    ¬denotes "::Module?" (doubleRead helper .mod .other true) := by
  simp [emit,helper,denotes,doubleRead,test,isModule,isClass]

#print axioms twice
end LookupDispatch

namespace LookupDispatch
open LoopLookup

theorem exactDouble {r : Site} (ok : emit r = some ty)
    (post : r.raises = true → doubleRead r tested returned extra ≠ .nil) :
    denotes ty (doubleRead r tested returned extra) ↔
    (test r.guard tested extra = true → denotes ty returned) := by
  by_cases h : test r.guard tested extra = true
  · simp [doubleRead,h]
  · simp [doubleRead,h]
    have eq : r.raises = false := by cases g : r.raises <;> simp_all [doubleRead]
    unfold emit at ok
    simp [eq] at ok
    rcases ok with ⟨g|g,rfl⟩ <;> simp [denotes,g]
#print axioms exactDouble
end LookupDispatch
