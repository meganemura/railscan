import HostPoolCore
open HostPool
namespace OriginPool

structure Origin where
  owner : String
  name : String
  original : String
  digest : String
  line : Nat
  deriving DecidableEq, Lean.FromJson

structure Evidence where
  entry : Record
  source : Option Origin
  deriving Lean.FromJson

def checked (expected : Array Origin) (e : Evidence) : Record :=
  if e.source.isSome && decide (expected[e.entry.methodId]? = e.source)
  then e.entry
  else { e.entry with row := {e.entry.row with effective := none, publicLookup := false} }

theorem linked {q : Request} {pool : Array Evidence}
    (ok : check (pool.map (checked expected)) q = true) (mem : k ∈ q.hosts) :
    ∃ i ∈ q.refs, ∃ e o, pool[i]? = some e ∧ expected[q.methodId]? = some o ∧
      e.source = some o ∧ e.entry.methodId = q.methodId ∧ e.entry.row.host = k ∧
      e.entry.row.publicLookup = true ∧ e.entry.row.effective = some 1 := by
  obtain ⟨i,hi,r,atIdx,hm,hk,hp,hv⟩ := exactHost ok mem
  rw [Array.getElem?_map] at atIdx
  cases h : pool[i]? with
  | none => simp [h] at atIdx
  | some e =>
    simp [h] at atIdx
    subst r
    unfold checked at hp hm hk hv
    split at hp
    next test =>
      simp only [test,ite_true] at hm hk hv
      obtain ⟨existsSource,agree⟩ := Bool.and_eq_true_iff.mp test
      obtain ⟨o,ho⟩ := Option.isSome_iff_exists.mp existsSource
      have eq := of_decide_eq_true agree
      rw [hm,ho] at eq
      exact ⟨i,hi,e,o,h,eq,ho,hm,hk,hp,hv⟩
    next => contradiction

#print axioms linked
end OriginPool

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let (origins,pool,qs) ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson?
    (α := Array OriginPool.Origin × Array OriginPool.Evidence × List Request))
  let records := pool.map (OriginPool.checked origins)
  IO.println (Lean.toJson (qs.map (check records))).compress
