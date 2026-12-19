import OriginReadCore
import ExitFlowCore
import BranchExitCore
open HostPool HostRead OriginPool
namespace BoundRead

inductive Rule where
  | linear (body : ExitFlow.Body)
  | branch (body : BranchExit.Input)
  deriving Lean.FromJson

def tag : BranchExit.Kind → String
  | .text => "text"
  | .yes | .no => "bool"
  | .absent => "nil"
  | .other => "other"

def allowed : Rule → List String
  | .linear b => b.allowed
  | .branch b => b.allowed.map tag

def valid : Rule → Bool
  | .linear b => ExitFlow.check b
  | .branch b => BranchExit.valid b

inductive Result : Rule → String → Prop where
  | linear : ExitFlow.Reach b i v → b.ops[i]? = some .leave → Result (.linear b) v
  | branch : BranchExit.Run b.env b.expr v → Result (.branch b) (tag v)

theorem bound (ok : valid r = true) (run : Result r v) : v ∈ allowed r := by
  cases run with
  | linear h exit => exact ExitFlow.normal ok h exit
  | branch h => exact List.mem_map.mpr ⟨_,BranchExit.normal ok h,rfl⟩

structure Method where
  source : Origin
  rule : Rule
  deriving Lean.FromJson

structure Row where
  proj : Projection
  tags : List String
  deriving Lean.FromJson

structure File where
  origins : Array Origin
  pool : Array Evidence
  methods : Array Method
  rows : List Row
  decoded : List Whole.Entry
  deriving Lean.FromJson

def eligible (f : File) (r : Row) (q : Request) (m : Method) :=
  HostPool.check (f.pool.map (checked f.origins)) q &&
  decide (f.origins[q.methodId]? = some m.source) && valid m.rule &&
  (allowed m.rule).all (r.tags.contains ·)

def choose (f : File) (r : Row) :=
  match r.proj.query with
  | none => r.proj.baseline
  | some q =>
    match f.methods[q.methodId]? with
    | none => r.proj.baseline
    | some m => if eligible f r q m then r.proj.candidate else r.proj.baseline

def accept (f : File) := Whole.check (f.rows.map (choose f)) f.decoded

theorem certified (ok : accept f = true) (mem : e ∈ f.decoded) :
    ∃ r ∈ f.rows, e = r.proj.baseline ∨
      ∃ q m, r.proj.query = some q ∧ f.methods[q.methodId]? = some m ∧
      e = r.proj.candidate ∧ f.origins[q.methodId]? = some m.source ∧
      OriginRead.linkedHosts f.origins f.pool q ∧
      ∀ v, Result m.rule v → v ∈ r.tags := by
  have eq := of_decide_eq_true (Bool.and_eq_true_iff.mp ok).1
  rw [← eq] at mem
  obtain ⟨r,hr,rfl⟩ := List.mem_map.mp mem
  refine ⟨r,hr,?_⟩
  unfold choose
  cases h : r.proj.query with
  | none => exact .inl rfl
  | some q =>
    dsimp only
    cases hm : f.methods[q.methodId]? with
    | none => exact .inl rfl
    | some m =>
      dsimp only
      split
      next yes =>
        simp only [eligible,Bool.and_eq_true,decide_eq_true_eq] at yes
        refine .inr ⟨q,m,rfl,hm,rfl,yes.1.1.2,fun _ hk => linked yes.1.1.1 hk,?_⟩
        intro v run
        exact List.contains_iff_mem.mp (List.all_eq_true.mp yes.2 v (bound yes.1.2 run))
      next => exact .inl rfl
#print axioms certified
end BoundRead

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let f ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := BoundRead.File))
  IO.println (Lean.toJson (BoundRead.accept f)).compress
