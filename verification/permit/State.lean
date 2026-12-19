import Permit
namespace Permit.State

-- Store tracks only the receiver reached by the eventual params read.
-- Preserve needs a frame proof for that location, including aliases.
inductive Step where
  | standardInstall | preserve | arbitraryWrite

inductive Run (standard : V → Prop) : List Step → V → V → Prop where
  | done : Run standard [] x x
  | install : standard y → Run standard rest y z →
      Run standard (.standardInstall :: rest) x z
  | keep : Run standard rest x z → Run standard (.preserve :: rest) x z
  | havoc : Run standard rest y z → Run standard (.arbitraryWrite :: rest) x z

def scan : List Step → Bool → Bool
  | [], known => known
  | .standardInstall :: rest, _ => scan rest true
  | .preserve :: rest, known => scan rest known
  | .arbitraryWrite :: rest, _ => scan rest false

theorem invariant {standard : V → Prop} {steps x z}
    (run : Run standard steps x z) (known : Bool)
    (initial : known = true → standard x)
    (ok : scan steps known = true) : standard z := by
  induction run generalizing known with
  | done => exact initial ok
  | install valid _ ih => exact ih true (fun _ => valid) ok
  | keep _ ih => exact ih known initial ok
  | havoc _ ih => exact ih false (fun h => by cases h) ok

-- A worst-case execution witnesses every refusal. This is exact for
-- the abstract two-state machine, not a claim of Ruby reachability.
theorem worst (steps : List Step) (start : Bool) :
    Run (· = true) steps start (scan steps start) := by
  induction steps generalizing start with
  | nil => exact .done
  | cons op rest ih =>
    cases op with
    | standardInstall => exact .install rfl (ih true)
    | preserve => exact .keep (ih start)
    | arbitraryWrite => exact .havoc (ih false)

theorem exactScan (steps : List Step) :
    scan steps false = true ↔ ∀ z, Run (· = true) steps false z → z = true := by
  constructor
  · intro ok z run
    exact invariant (standard := fun b : Bool => b = true) run false (fun h => by cases h) ok
  · intro all
    exact all _ (worst steps false)

#print axioms exactScan

-- A separate extraction obligation binds every eligible send to a
-- verified state trace. It cannot be supplied by a single sample.
def Traces (w : World V) : Prop :=
  ∀ d p x y, p.write = Write.literal → Eligible w d p → w.send p x y →
    ∃ steps start, Run w.standard steps start x ∧ scan steps false = true

theorem installation {w : World V} (traces : Traces w) : Installation w := by
  intro d p x y literal eligible sent
  obtain ⟨_, _, run, ok⟩ := traces d p x y literal eligible sent
  exact invariant run false (fun h => by cases h) ok

theorem application {w : World V} {d rows rbs} (ok : accepts d rows rbs = true)
    (facts : Facts w rows) (cover : Covered w d)
    (traces : Traces w) (api : RailsPermit w) :
    d.paths ≠ [] ∧ declaration d = rbs ∧ ∀ y, w.returns d y → w.parameters y :=
  sound w ok facts cover (installation traces) api

theorem interference :
    Run (· = true) [.standardInstall, .arbitraryWrite] false false ∧
    Run (· = true) [.standardInstall, .arbitraryWrite] false true :=
  ⟨.install rfl (.havoc .done), .install rfl (.havoc .done)⟩

example : scan [.standardInstall, .preserve] false = true := rfl
example : scan [.standardInstall, .arbitraryWrite] false = false := rfl
example : scan [.arbitraryWrite, .standardInstall] false = true := rfl
example : scan [.preserve] false = false := rfl

#print axioms installation
#print axioms interference
#print axioms application
end Permit.State
