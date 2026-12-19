import WholeCore
import HostPoolCore
namespace HostRead

structure Projection where
  baseline : Whole.Entry
  candidate : Whole.Entry
  query : Option HostPool.Request
  deriving Lean.FromJson

def pick (pool : Array HostPool.Record) (p : Projection) :=
  match p.query with
  | none => p.baseline
  | some q => if HostPool.check pool q then p.candidate else p.baseline

def witnessed (pool : Array HostPool.Record) (q : HostPool.Request) :=
  ∀ k ∈ q.hosts, ∃ i ∈ q.refs, ∃ e, pool[i]? = some e ∧ e.methodId = q.methodId ∧
    e.row.host = k ∧ e.row.publicLookup = true ∧ e.row.effective = some 1

theorem transport {rows : List Projection} {P : Whole.Entry → Prop}
    (baseline : ∀ p ∈ rows, P p.baseline)
    (typed : ∀ p ∈ rows, ∀ q, p.query = some q → witnessed pool q → P p.candidate)
    (read : Whole.check (rows.map (pick pool)) decoded = true) :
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
    next ok => exact typed p hp q h (fun _ hk => HostPool.exactHost ok hk)
    next => exact baseline p hp

#print axioms transport
end HostRead

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let (pool,rows,reads) ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson?
    (α := Array HostPool.Record × List HostRead.Projection × List (List Whole.Entry)))
  let expected := rows.map (HostRead.pick pool)
  IO.println (Lean.toJson (reads.map (Whole.check expected))).compress
