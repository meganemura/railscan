import ScopeLayers
open Body Layers
namespace CallScope

structure Site where
  site : String
  context : String
  target : String
  arguments : String
  evidence : String
  checked : Bool
  deriving DecidableEq, Lean.FromJson

def identity (a : Site) := (a.site,a.context,a.target)

structure Snapshot where
  lock : String
  closure : String
  calls : List Site
  complete : Bool
  deriving DecidableEq, Lean.FromJson

def populated (s : String) := !s.trimAscii.isEmpty

def valid (a : Snapshot) :=
  a.complete && populated a.lock && populated a.closure && !a.calls.isEmpty &&
  (a.calls.all fun c => c.checked &&
    [c.site,c.context,c.target,c.arguments,c.evidence].all populated) &&
  decide (a.calls.map identity).Nodup

-- No digest injectivity assumption. Row order has no bearing on validity.
def same (a b : Snapshot) := a.lock = b.lock ∧ a.closure = b.closure ∧ a.calls.Perm b.calls
instance (a b : Snapshot) : Decidable (same a b) := by unfold same; infer_instance
def accept (old live : Snapshot) := valid old && valid live && decide (same old live)

structure Invocation where
  world : World
  initial : State
  args : List V
  blockGiven : Bool

-- Reaching a site must establish its checked inputs independently of its return.
def covered (a : Snapshot) (reach : Invocation → Prop) (input : Site → Invocation → Prop) :=
  ∀ i, reach i → ∃ c ∈ a.calls, input c i

def resultAt (expr : Expr) (R : Invocation → V → State → Prop) (i : Invocation) :=
  ∀ n v post, Allows i.world n expr i.initial (.normal v) post → R i v post

theorem specialize (fresh : accept old live = true)
    (closure : covered live reach input)
    (lemmas : ∀ c ∈ old.calls, ∀ i, input c i → resultAt expr R i)
    (here : reach i) : resultAt expr R i := by
  obtain ⟨c,mem,ok⟩ := closure i here
  have eq : same old live := of_decide_eq_true (Bool.and_eq_true_iff.mp fresh).2
  exact lemmas c (eq.2.2.mem_iff.mpr mem) i ok

theorem invalidate {g : ProofGraph}
    (gate : g.current key = true → accept old live = true)
    (change : ¬same old live ∨ valid live = false)
    (path : Depends g parent key) : ready g n parent = false := by
  apply withdraw path
  apply Bool.eq_false_iff.mpr
  intro h
  have ok := gate h
  simp only [accept,Bool.and_eq_true,decide_eq_true_eq] at ok
  exact change.elim (fun bad => bad ok.2) (fun bad => by simp [bad] at ok)
#print axioms specialize
#print axioms invalidate
end CallScope

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let tests ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List CallScope.Snapshot))
  let some old := tests.head? | throw (IO.userError "empty")
  IO.println (Lean.toJson (tests.map CallScope.valid)).compress
  IO.println (Lean.toJson (tests.map (CallScope.accept old))).compress
