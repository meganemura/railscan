import Once
namespace Mutable.Revisit
open Observer Yield.Setup

-- The outer iterator may enter arbitrarily many times. The read
-- operates on register a every time. No program point between reset
-- and read can dispatch another effect in this small grammar.
structure Visit where
  prior : List Op
  tail : List Op
  deriving DecidableEq

def reset := Op.edit false (.replace [.fresh true])

def run (replace : Bool) : List Visit → Store → List Tag
  | [], _ => []
  | v::vs, s =>
    let t := v.prior.foldl step s
    let r := if replace then step t reset else t
    r.heap (r.env false) ++ run replace vs (v.tail.foldl step r)

def closed (visits : List Visit) :=
  visits.all fun v => decide (Op.barrier ∉ v.prior ∧ Op.barrier ∉ v.tail)

-- Must establish builtin reset/reader, binder and constructor facts
-- for every dynamic entry, including redo and nested re-invocations.
def certify (stable : Bool) (visits : List Visit) :=
  stable && !visits.isEmpty && closed visits

theorem repeated (visits : List Visit) (s : Store) :
    run true visits s = List.replicate visits.length .token := by
  induction visits generalizing s with
  | nil => rfl
  | cons v vs ih =>
    simp [run,ih,reset,step,change,applyEdit,span,Sigfactory.ArrayGap.splice,tag,
      List.replicate_succ]

theorem sound {visits stable} (ok : certify stable visits = true) (s : Store) :
    stable = true ∧ closed visits = true ∧
    run true visits s ≠ [] ∧ ∀ x ∈ run true visits s, x = Tag.token := by
  simp [certify] at ok
  rw [repeated]
  simp [ok.1.1,ok.1.2,ok.2]

-- With no dominating reset, two entries can suffice to invalidate a
-- claim that holds after one. This is a counterexample to extrapolation.
def dirty : Visit := ⟨[],[.edit false (.push .outside)]⟩
example : run false [dirty] start = [.token] ∧
    run false [dirty,dirty] start = [.token,.token,.external] := by decide +kernel
example : certify false [dirty] = false ∧ certify true [⟨[.barrier],[]⟩] = false :=
  by decide +kernel

#print axioms sound
end Mutable.Revisit
