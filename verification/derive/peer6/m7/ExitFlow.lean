import Lean.Data.Json
namespace ExitFlow

inductive Op where
  | marker
  | opaque
  | send (key : String)
  | pushNil
  | leave
  deriving Lean.FromJson, DecidableEq

structure Contract where
  key : String
  tags : List String
  deriving Lean.FromJson

abbrev Table := List Contract

def range (t : Table) : Op → List String
  | .pushNil => ["nil"]
  | .send k => ((t.find? (fun c => c.key == k)).map Contract.tags).getD []
  | _ => []

structure Body where
  ops : Array Op
  table : Table
  allowed : List String
  deriving Lean.FromJson

def guarded (b : Body) (i : Nat) :=
  if b.ops[i]? == some .leave then
    let tags := range b.table (b.ops[i-1]?.getD .opaque)
    i != 0 && !tags.isEmpty && tags.all (b.allowed.contains ·)
  else true

def check (b : Body) :=
  b.ops.contains .leave && (List.range b.ops.size).all (guarded b)

-- Every ordinary jump targets an explicit marker. Other instructions
-- may change the stack top arbitrarily, except for normal result bounds.
inductive Effect (t : Table) : Op → String → Prop where
  | mark : Effect t .marker v
  | any : Effect t .opaque v
  | nil : Effect t .pushNil "nil"
  | send : v ∈ range t (.send k) → Effect t (.send k) v

inductive Reach (b : Body) : Nat → String → Prop where
  | start : Reach b 0 v
  | jump : Reach b i v → b.ops[j]? = some .marker → Reach b j w
  | step : Reach b i v → b.ops[i]? = some op → Effect b.table op w → Reach b (i+1) w

theorem normal (ok : check b = true) (run : Reach b i v)
    (exit : b.ops[i]? = some .leave) : v ∈ b.allowed := by
  have lt : i < b.ops.size := by
    apply Classical.byContradiction
    intro h
    simp [Array.getElem?_eq_none (Nat.le_of_not_gt h)] at exit
  have good := List.all_eq_true.mp (Bool.and_eq_true_iff.mp ok).2 i (List.mem_range.mpr lt)
  simp only [guarded,exit,beq_self_eq_true,ite_true] at good
  cases run with
  | start => simp at good
  | jump _ marker => simp [marker] at exit
  | step prev atOp effect =>
    simp only [Nat.add_sub_cancel,atOp,Option.getD_some] at good
    have all := (Bool.and_eq_true_iff.mp good).2
    apply List.contains_iff_mem.mp
    apply List.all_eq_true.mp all
    cases effect with
    | mark | any => simp [range] at good
    | nil => simp [range]
    | send h => exact h

#print axioms normal
end ExitFlow

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List ExitFlow.Body))
  IO.println (Lean.toJson (cases.map ExitFlow.check)).compress
