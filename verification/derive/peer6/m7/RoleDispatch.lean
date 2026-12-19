import RoleState
namespace RoleDispatch
open RoleState
abbrev Contracts := List (String × List String)

def check (ts : List String) (cs : Contracts) (out : List String) : Bool :=
  !ts.isEmpty && ts.all fun c =>
    match cs.lookup c with
    | none => false
    | some ret => !ret.isEmpty && ret.all (· ∈ out)

-- A normal delegated call has already read the target. Later mutations
-- of the association need not preserve its identity.
theorem dispatch {ts cs out s t c v}
    (verified : check ts cs out = true)
    (start : Good ts s) (run : Trace ts s t)
    (read : t.target = some c)
    (contract : ∀ ret, List.lookup c cs = some ret → v ∈ ret) :
    v ∈ out := by
  have mem := (after start run).1.2 c read
  simp only [check, Bool.and_eq_true] at verified
  have ok := List.all_eq_true.mp verified.2 c mem
  cases eq : cs.lookup c with
  | none => simp [eq] at ok
  | some ret =>
    simp only [eq, Bool.and_eq_true] at ok
    exact of_decide_eq_true (List.all_eq_true.mp ok.2 v (contract ret eq))
#print axioms dispatch
end RoleDispatch
