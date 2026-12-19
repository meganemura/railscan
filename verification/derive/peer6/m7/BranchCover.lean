import Lean.Data.Json
namespace BranchCover
structure Certificate where
  paths : List (List String)
  result : List String
  deriving Lean.FromJson

def check (c : Certificate) :=
  !c.paths.isEmpty && c.paths.all fun arm =>
    !arm.isEmpty && arm.all fun ty => decide (ty ∈ c.result)

def admits (sem : String → V → Prop) (types : List String) (v : V) :=
  ∃ ty ∈ types, sem ty v

theorem covered {c : Certificate} (sem : String → V → Prop) (ok : check c = true)
    (path : arm ∈ c.paths) (normal : admits sem arm v) : admits sem c.result v := by
  obtain ⟨ty,member,h⟩ := normal
  have branch := List.all_eq_true.mp (Bool.and_eq_true_iff.mp ok).2 arm path
  exact ⟨ty,of_decide_eq_true (List.all_eq_true.mp (Bool.and_eq_true_iff.mp branch).2 ty member),h⟩

-- Reject omission of any required alternative, even a rescued exit.
def exactJoin (c : Certificate) :=
  check c && c.result.all fun ty => decide (ty ∈ c.paths.flatten)

theorem justified {c : Certificate} (ok : exactJoin c = true) (h : ty ∈ c.result) :
    ∃ branch ∈ c.paths, ty ∈ branch := by
  exact List.mem_flatten.mp (of_decide_eq_true (List.all_eq_true.mp (Bool.and_eq_true_iff.mp ok).2 ty h))
#print axioms covered
#print axioms justified
end BranchCover

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cs ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List BranchCover.Certificate))
  IO.println (Lean.toJson (cs.map BranchCover.exactJoin)).compress
