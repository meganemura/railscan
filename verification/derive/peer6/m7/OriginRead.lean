import OriginPoolCore
import HostReadCore
open HostPool HostRead OriginPool
namespace OriginRead

def linkedHosts (expected : Array Origin) (pool : Array Evidence) (q : Request) :=
  ∀ k ∈ q.hosts, ∃ i ∈ q.refs, ∃ e o, pool[i]? = some e ∧ expected[q.methodId]? = some o ∧
    e.source = some o ∧ e.entry.methodId = q.methodId ∧ e.entry.row.host = k ∧
    e.entry.row.publicLookup = true ∧ e.entry.row.effective = some 1

theorem transport {pool : Array Evidence} {rows : List Projection} {P : Whole.Entry → Prop}
    (baseline : ∀ p ∈ rows, P p.baseline)
    (typed : ∀ p ∈ rows, ∀ q, p.query = some q → linkedHosts expected pool q → P p.candidate)
    (read : Whole.check (rows.map (pick (pool.map (checked expected)))) decoded = true) :
    ∀ e ∈ decoded, P e := by
  refine Whole.transport (Safe := P) read ?_
  intro e mem
  obtain ⟨p,hp,rfl⟩ := List.mem_map.mp mem
  unfold pick
  cases h : p.query with
  | none => exact baseline p hp
  | some q =>
    dsimp only
    split
    next ok => exact typed p hp q h (fun _ hk => linked ok hk)
    next => exact baseline p hp

#print axioms transport
end OriginRead

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let (origins,pool,rows,decoded) ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson?
    (α := Array Origin × Array Evidence × List Projection × List Whole.Entry))
  IO.println (Lean.toJson (Whole.check (rows.map (pick (pool.map (checked origins)))) decoded)).compress
