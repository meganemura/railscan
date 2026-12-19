import RoleState
import Lean.Data.Json
namespace RoleOutput
open RoleState

structure Layout where
  instances : List String
  classes : List String
  build : List String
  writerInput : List String
  writerReturn : List String
  reload : List String
  name : List String
  singles : List (List String)
  ids : List (List String)
  deriving Lean.FromJson, DecidableEq

def expected (ts : List String) : Layout :=
  let nullable := ts ++ ["nil"]
  ⟨nullable,ts.map ("@" ++ ·),ts,nullable,nullable,nullable,["String"],
    ts.map (fun c => [c,"nil"]),ts.map (fun _ => ["Integer","nil"])⟩

def atom (t : Option String) := t.getD "nil"

theorem member {ts t} (h : Member ts t) : atom t ∈ ts ++ ["nil"] := by
  cases t with
  | none => exact List.mem_append_right _ (List.mem_cons_self ..)
  | some c => exact List.mem_append_left _ (h c rfl)

theorem readers {ts s t layout} (verified : layout = expected ts)
    (start : Good ts s) (run : Trace ts s t) :
    atom t.target ∈ layout.instances ∧
    (∀ c, t.discriminator = some c → "@" ++ c ∈ layout.classes ∧ c ∈ layout.build) ∧
    (∀ (i : Nat) c, ts[i]? = some c → layout.singles[i]? = some [c,"nil"] ∧
      atom (reader c t) ∈ [c,"nil"]) := by
  subst layout
  obtain ⟨disc,target,matchName⟩ := projected start run
  refine ⟨member target,fun c h => ⟨List.mem_map_of_mem (disc c h),disc c h⟩,?_⟩
  intro i c idx
  constructor
  · simp [expected,idx]
  · cases e : reader c t with
    | none => simp [atom]
    | some a => simp [atom,matchName c a e]

theorem reload {ts s t layout} (verified : layout = expected ts)
    (start : Good ts s) (run : Trace ts s t) :
    atom t.target ∈ layout.reload := by
  subst layout
  exact member (after start run).1.2

theorem write {ts s t id layout} (verified : layout = expected ts)
    (start : Good ts s) (typed : atom t ∈ layout.writerInput)
    (nominal : t ≠ some "nil") :
    Good ts ⟨t,t,id⟩ ∧ atom t ∈ layout.writerReturn := by
  subst layout
  refine ⟨preserve start (.assign _ _ _ ?_),typed⟩
  intro c he
  subst t
  simpa [expected,atom,show c ≠ "nil" from fun eq => nominal (by rw [eq])] using typed

theorem ids {ts layout} (verified : layout = expected ts)
    {i : Nat} {c} (index : ts[i]? = some c) (s : State) :
    layout.ids[i]? = some ["Integer","nil"] ∧
    (if (conditionalId c s).isSome then "Integer" else "nil") ∈ ["Integer","nil"] := by
  subst layout
  constructor
  · simp [expected,index]
  · split <;> simp

#print axioms readers
#print axioms write
#print axioms ids
end RoleOutput
def main (args : List String) : IO Unit := do
  let bytes ← IO.FS.readFile args.head!
  let rs ← IO.ofExcept (Lean.Json.parse bytes >>= Lean.fromJson? (α := List (List String × RoleOutput.Layout)))
  IO.println (Lean.toJson (rs.map fun (ts,l) => decide (l = RoleOutput.expected ts ∧ "nil" ∉ ts ∧ ts ≠ []))).compress
