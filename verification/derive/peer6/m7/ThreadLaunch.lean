import Lean.Data.Json
open Lean
namespace ThreadLaunch

structure Inputs where
  parties : Nat
  bytes : Nat
  param : String
  barrier : String
  args : Nat
  block : Bool
  thread : String
  deriving FromJson

def check (r : Inputs) :=
  decide (0 < r.parties ∧ r.parties ≤ (2 ^ (r.bytes * 8 - 2) - 1)) &&
  r.param == "::Integer" && r.barrier == "::Concurrent::CyclicBarrier" &&
  r.args == 0 && r.block && r.thread == "::Thread"

inductive State where
  | running | waiting | finished | failed

structure Handle where
  id : Nat
  state : State

-- Starting a thread need not wait for a successful block return.
inductive Spawn : Nat → List Handle → Prop where
  | zero : Spawn 0 []
  | step : Spawn n hs → Spawn (n+1) (⟨n,status⟩ :: hs)

theorem identity (ev : Spawn n hs) :
    hs.length = n ∧ (hs.map Handle.id).Nodup ∧ ∀ h ∈ hs, h.id < n := by
  induction ev with
  | zero => simp
  | @step n hs status ev ih =>
    obtain ⟨len,unique,lt⟩ := ih
    refine ⟨by simp [len],List.nodup_cons.mpr ⟨?_,unique⟩,?_⟩
    · intro m
      obtain ⟨h,mem,eq⟩ := List.mem_map.mp m
      exact (Nat.ne_of_lt (lt h mem)) eq
    · intro h m
      rcases List.mem_cons.mp m with rfl | mem
      · exact Nat.lt_succ_self _
      · exact Nat.lt_succ_of_lt (lt h mem)

theorem collected (ok : check r = true) (ev : Spawn r.parties hs) :
    0 < hs.length ∧ hs.length ≤ (2 ^ (r.bytes * 8 - 2) - 1) ∧ r.thread = "::Thread" ∧
    (hs.map Handle.id).Nodup := by
  simp only [check,Bool.and_eq_true,decide_eq_true_eq,beq_iff_eq] at ok
  rw [(identity ev).1]
  exact ⟨ok.1.1.1.1.1.1,ok.1.1.1.1.1.2,ok.2,(identity ev).2.1⟩

example : Spawn 2 [⟨1,.failed⟩,⟨0,.waiting⟩] := .step (.step .zero)
#print axioms collected
end ThreadLaunch
def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List ThreadLaunch.Inputs)
    | throw (IO.userError "bad inputs")
  IO.println (toJson (rows.map ThreadLaunch.check)).compress
