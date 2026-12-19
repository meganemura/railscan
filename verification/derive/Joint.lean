import Composition
import StringBody

namespace Joint
open Composition

-- The target identity is supplied separately from the evidence.
structure Claim where
  id : String
  parts : List String
  active : Bool
  deriving Lean.FromJson

structure Row where
  slot : Slot
  fragment : Option Claim
  deriving Lean.FromJson

-- A disagreement is an error even when one candidate is more precise.
def merge (a b : Option String) : Option String :=
  match a, b with
  | none, none => some "untyped"
  | some x, none | none, some x => some x
  | some x, some y => if x = y then some x else none

theorem agree {a b t} (h : merge a b = some t) :
    (∀ r, a = some r → r = t) ∧ (∀ r, b = some r → r = t) := by
  cases a <;> cases b <;> simp [merge] at *
  all_goals simp_all
  exact h.1.symm.trans h.2

def primary (s : Slot) : Option String :=
  if s.rule = "import" then none else s.paths.bind fun ps => (Composition.join ps).bind render

def choose (r : Row) : Option String :=
  match r.fragment with
  | none => some (expected r.slot)
  | some c =>
    if c.id = r.slot.id ∧ StringBody.eligible c.parts = true then
      merge (primary r.slot) (if c.active then some "::String" else none)
    else none

theorem stringBound {r : Row} {c : Claim} {t v}
    (frag : r.fragment = some c) (active : c.active = true)
    (ok : choose r = some t) (run : StringBody.Run c.parts v)
    (normal : v ≠ .raised) :
    c.id = r.slot.id ∧ t = "::String" ∧ v = .text := by
  simp only [choose,frag,active,ite_true] at ok
  split at ok
  · rename_i h
    exact ⟨h.1, ((agree ok).2 _ rfl).symm, StringBody.bound run h.2 normal⟩
  · contradiction

structure Certificate where
  rows : List Row
  observed : List (String × String)
  deriving Lean.FromJson

def emit (r : Row) := (r.slot.id,choose r)
def check (c : Certificate) : Bool :=
  decide (c.rows.map (fun r => r.slot.id)).Nodup &&
    c.rows.all (fun r => aligned r.slot) &&
    decide (c.rows.map emit = c.observed.map fun p => (p.1,some p.2))

theorem everyRow {c : Certificate} (ok : check c = true) {r} (mem : r ∈ c.rows) :
    aligned r.slot = true ∧ ∃ t, (r.slot.id,t) ∈ c.observed ∧ choose r = some t := by
  obtain ⟨both,eq⟩ := Bool.and_eq_true_iff.mp ok
  refine ⟨List.all_eq_true.mp (Bool.and_eq_true_iff.mp both).2 _ mem,?_⟩
  have h : emit r ∈ c.rows.map emit := List.mem_map.mpr ⟨r,mem,rfl⟩
  rw [of_decide_eq_true eq] at h
  obtain ⟨⟨k,t⟩,ht,e⟩ := List.mem_map.mp h
  simp [emit] at e
  exact ⟨t,e.1 ▸ ht,e.2.symm⟩

-- A surviving primary proof constrains the final signature even when
-- another proof is present. A fallback alone cannot discharge this premise.
theorem primaryBound {r : Row} {t ps ts p tag v ty}
    (ok : choose r = some t) (derived : r.slot.rule ≠ "import")
    (paths : r.slot.paths = some ps) (joined : Composition.join ps = some ts)
    (result : render ts = some ty) (path : p ∈ ps) (input : tag ∈ inputs p)
    (run : Run tag p.ops v) (normalExit : v ≠ .raised) : accepts t v := by
  have h : ty = t := by
    cases frag : r.fragment with
    | none => simpa [choose,frag,expected,paths,joined,result] using ok
    | some cl =>
      simp only [choose,frag] at ok
      split at ok
      · exact (agree ok).1 _ (by simp [primary,derived,paths,joined,result])
      · contradiction
  rw [← h]
  exact Composition.normal joined path input run result normalExit

#print axioms primaryBound
#print axioms agree
#print axioms stringBound
#print axioms everyRow
end Joint

open Lean
def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected joint certificates")
  let cs ← IO.ofExcept (fromJson? (α := List Joint.Certificate) (← IO.ofExcept (Json.parse (← IO.FS.readFile path))))
  IO.println (toJson (cs.map Joint.check)).compress
