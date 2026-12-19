import Lean.Data.Json
namespace SharedWriter
variable {Side V : Type}
-- The two access paths share one cell. Every successful assignment stores
-- and returns its argument. Other effects must preserve the cell invariant.
def valid (read : Side → V → Prop) (x : V) := ∀ side, read side x

inductive Trace (write : Side → V → Prop) (initial : V) : V → Prop where
  | start : Trace write initial initial
  | put : Trace write initial old → write side x → Trace write initial x

theorem safe_iff {read write : Side → V → Prop} {initial : V} :
    (∀ v, Trace write initial v → valid read v) ↔
    valid read initial ∧ ∀ writer x, write writer x → valid read x := by
  constructor
  · intro h
    exact ⟨h _ .start,fun _ _ hx => h _ (.put .start hx)⟩
  · rintro ⟨init,step⟩ v h
    cases h with
    | start => exact init
    | put _ ok => exact step _ _ ok

theorem bounded {read write : Side → V → Prop} {initial : V}
    (init : valid read initial) (step : ∀ w x, write w x → valid read x)
    {sub : V → Prop} (bound : ∀ a, sub a → write who a)
    (arg : sub x) (before : Trace write initial v) :
    sub x ∧ Trace write initial x ∧ valid read x := by
  have after := Trace.put before (bound _ arg)
  exact ⟨arg,after,safe_iff.mpr ⟨init,step⟩ _ after⟩

example : ¬ ∀ v, Trace (fun _ : Bool => fun _ : Bool => True) true v →
    valid (fun _ : Bool => fun x => x = true) v := by
  intro h
  have bad := h false (.put (side := false) .start trivial) true
  contradiction
#print axioms safe_iff
#print axioms bounded
end SharedWriter

namespace SharedWriter
structure Cell where
  instanceRead : List String
  classRead : List String
  instanceWrite : List String
  classWrite : List String
  deriving Lean.FromJson

def Cell.read (c : Cell) (b : Bool) := if b then c.classRead else c.instanceRead
def Cell.write (c : Cell) (b : Bool) := if b then c.classWrite else c.instanceWrite
def Cell.ok (c : Cell) : Bool :=
  [true,false].all fun b => (c.write b).all fun x =>
    decide (x ∈ c.instanceRead ∧ x ∈ c.classRead)
def fits (meaning : String → V → Prop) (xs : List String) (v : V) :=
  ∃ tag ∈ xs, meaning tag v

theorem certified {c : Cell} (checked : c.ok = true) (meaning : String → V → Prop)
    (init : valid (fun b => fits meaning (c.read b)) initial)
    (h : Trace (fun b => fits meaning (c.write b)) initial x) :
    valid (fun b => fits meaning (c.read b)) x := by
  refine safe_iff.mpr ⟨init, ?_⟩ _ h
  rintro b v ⟨tag,mem,typed⟩ side
  unfold Cell.ok at checked
  have branches := List.all_eq_true.mp checked b (by cases b <;> simp)
  have both := of_decide_eq_true (List.all_eq_true.mp branches tag mem)
  exact ⟨tag,by cases side; exact both.1; exact both.2,typed⟩
#print axioms certified
end SharedWriter

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cs ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List SharedWriter.Cell))
  IO.println (Lean.toJson (cs.map SharedWriter.Cell.ok)).compress
