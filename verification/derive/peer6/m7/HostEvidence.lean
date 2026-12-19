import ProviderProbe
import Lean.Data.Json
namespace HostEvidence

structure Row where
  host : Nat
  effective : Option Nat
  publicLookup : Bool
  deriving Lean.FromJson

def observe (r : Row) : ProviderProbe.Observation :=
  ⟨[],r.effective,r.publicLookup⟩

structure Batch where
  hosts : List Nat
  rows : List Row
  expected : Nat
  deriving Lean.FromJson

def valid (b : Batch) :=
  b.expected == 1 && b.rows.map Row.host == b.hosts && decide b.hosts.Nodup &&
  ProviderProbe.allows b.expected (b.rows.map observe)

theorem covered {b : Batch} (ok : valid b = true) (inScope : k ∈ b.hosts) :
    ∃ r ∈ b.rows, r.host = k ∧ r.publicLookup = true ∧ r.effective = some b.expected := by
  simp only [valid,Bool.and_eq_true,beq_iff_eq] at ok
  rw [← ok.1.1.2] at inScope
  obtain ⟨r,mem,eq⟩ := List.mem_map.mp inScope
  exact ⟨r,mem,eq,ProviderProbe.transfer ok.2 (List.mem_map.mpr ⟨r,mem,rfl⟩)
    rfl (fun h => h)⟩

theorem normal {b : Batch} {V : Type} {accept : V → Prop} {v : V}
    (ok : valid b = true) (inScope : k ∈ b.hosts)
    (stable : ∀ r ∈ b.rows, r.host = k → r.publicLookup = true → actual = r.effective)
    (contract : actual = some b.expected → accept v) : accept v := by
  obtain ⟨r,mem,eq,pub,defn⟩ := covered ok inScope
  exact contract ((stable r mem eq pub).trans defn)

#print axioms covered
#print axioms normal
end HostEvidence

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List HostEvidence.Batch))
  IO.println (Lean.toJson (cases.map HostEvidence.valid)).compress
