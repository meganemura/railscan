import Lean.Data.Json
namespace ScopedForward

structure Cert where
  target : String
  resolved : String
  expected : String
  decoded : String
  active : List Nat
  needs : List Nat
  deriving Lean.FromJson

def check (c : Cert) :=
  c.target == c.resolved && c.expected == c.decoded &&
  !c.needs.isEmpty && c.needs.all (fun i => c.active.contains i)

-- Include argument binding, block and receiver context in A; S includes heap
-- and current scope. The bridge may change scope before and after dispatch.
variable {S A V : Type}
abbrev Dispatch (S A V : Type) := String → S → A → V → S → Prop
inductive Normal (call : Dispatch S A V) (enter leave : S → S → Prop)
    (name : String) (s : S) (args : A) (value : V) (post : S) : Prop
  | nested : call name s args value post → Normal call enter leave name s args value post
  | wrapped : enter s inside → call name inside args value done → leave done post →
      Normal call enter leave name s args value post

theorem sound (call : Dispatch S A V) (input : String → S → A → Prop)
    (result : String → S → V → Prop)
    (ok : check c = true)
    (typed : (∀ i ∈ c.needs, i ∈ c.active) →
      ∀ s a v post, input c.expected s a → call c.target s a v post → result c.expected post v)
    (before : ∀ s t a, enter s t → input c.expected s a → input c.expected t a)
    (after : ∀ s t v, leave s t → result c.expected s v → result c.expected t v)
    (arg : input c.decoded s args)
    (run : Normal call enter leave c.resolved s args v post) : result c.decoded post v := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
  have ready := typed (fun i h => List.contains_iff_mem.mp (List.all_eq_true.mp ok.2 i h))
  rw [← ok.1.1.1] at run
  rw [← ok.1.1.2] at arg ⊢
  cases run with
  | nested exec => exact ready _ _ _ _ arg exec
  | wrapped start exec finish => exact after _ _ _ finish (ready _ _ _ _ (before _ _ _ start arg) exec)

#print axioms sound
end ScopedForward

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List ScopedForward.Cert))
  IO.println (Lean.toJson (cases.map ScopedForward.check)).compress
