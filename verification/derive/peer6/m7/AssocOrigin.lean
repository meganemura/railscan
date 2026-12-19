import Lean
namespace AssocOrigin
-- A group is enabled only when all its semantic premises remain
-- established. Shared failures require disabling every affected group.
def retain (enabled : String → Bool) (xs : List String) := xs.any enabled

theorem coverage {P : Prop} (ok : retain enabled xs = true)
    (sources : ∀ k ∈ xs, enabled k = true → P) : P := by
  obtain ⟨k,mem,h⟩ := List.any_eq_true.mp ok
  exact sources k mem h

theorem lost : retain enabled xs = false ↔ ∀ k ∈ xs, enabled k = false := by
  simp [retain]

theorem monotone (imp : ∀ k, small k = true → large k = true)
    (kept : retain small xs = true) : retain large xs = true := by
  obtain ⟨k,m,h⟩ := List.any_eq_true.mp kept
  exact List.any_eq_true.mpr ⟨k,m,imp k h⟩

#print axioms coverage
#print axioms lost
#print axioms monotone
end AssocOrigin

open AssocOrigin
def main (args : List String) : IO Unit := do
  let file := args.head! ++ "/assoc_origins.json"
  let rs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile file) >>= Lean.fromJson? (α := List (List String)))
  let groups := ["delegated","open_hosts","writes","dirty","assoc","job","poly","poly_cache","assoc_chain0"]
  unless rs.flatten.eraseDups.length == 9 && rs.flatten.all groups.contains && rs.length == 782 do throw (IO.userError "size")
  for i in [:512] do
    let enabled := fun k => i.testBit (groups.idxOf k)
    let n := (rs.filter (retain enabled)).length
    let expected := (groups.zip [99,21,21,14,592,2,12,12,8]).foldl
      (fun sum (k,v) => if enabled k then sum + v else sum) 0
    let extra := if enabled "dirty" || enabled "assoc" then 1 else 0
    unless n == expected + extra do throw (IO.userError s!"mask {i} {groups}")
  IO.println "512 origin masks"
