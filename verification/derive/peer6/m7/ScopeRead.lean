import ReturnCore
open BoundRead
namespace ScopeRead

structure Host where
  id : Nat
  helpers : List String
  deriving Lean.FromJson

structure Demand where
  key : String
  receiver : String
  provider : String
  name : String
  deriving Lean.FromJson

structure Inventory where
  hosts : List Host
  needs : List Demand
  deriving Lean.FromJson

def covers (hosts : List Host) (d : Demand) :=
  (hosts.filter fun h => h.helpers.contains d.receiver).map Host.id

def matchesRow (f : BoundRead.File) (hs : List Host) (d : Demand) (r : Row) :=
  match r.proj.query with
  | none => false
  | some q =>
    match f.origins[q.methodId]? with
    | none => false
    | some o => d.key == r.proj.candidate.key && d.key == r.proj.baseline.key &&
        d.provider == o.owner && d.name == o.name && covers hs d == q.hosts

def validate (f : BoundRead.File) (inv : Inventory) :=
  ReturnRead.validate f && decide (inv.hosts.map Host.id).Nodup &&
  (f.rows.all fun r => r.proj.query.isNone || inv.needs.any (matchesRow f inv.hosts · r)) &&
  inv.needs.all (fun d => f.rows.any (matchesRow f inv.hosts d))

theorem scope (ok : validate f inv = true) (mem : e ∈ f.decoded)
    (newEntry : ∀ r ∈ f.rows, e ≠ r.proj.baseline) :
    ∃ d ∈ inv.needs, ∃ r ∈ f.rows, ∃ (q : HostPool.Request) (m : Method),
      d.key = e.key ∧ d.provider = m.source.owner ∧ d.name = m.source.name ∧
      f.methods[q.methodId]? = some m ∧ OriginRead.linkedHosts f.origins f.pool q ∧
      (∀ h ∈ inv.hosts, d.receiver ∈ h.helpers → h.id ∈ q.hosts) ∧
      ReturnRead.parse e = some r.tags ∧ ∀ v, Result m.rule v → v ∈ r.tags := by
  simp only [validate,Bool.and_eq_true] at ok
  obtain ⟨r,hr,q,m,hq,hm,eq,src,links,parsed,safe⟩ :=
    ReturnRead.inclusion ok.1.1.1 mem newEntry
  have find := List.all_eq_true.mp ok.1.2 r hr
  simp only [hq,Option.isNone_some,Bool.false_or,List.any_eq_true] at find
  obtain ⟨d,hd,yes⟩ := find
  simp only [matchesRow,hq,src,Bool.and_eq_true,beq_iff_eq] at yes
  refine ⟨d,hd,r,hr,q,m,yes.1.1.1.1.trans (congrArg Whole.Entry.key eq.symm),
    yes.1.1.2,yes.1.2,hm,links,?_,parsed,safe⟩
  intro h hh member
  rw [← yes.2]
  exact List.mem_map.mpr ⟨h,List.mem_filter.mpr ⟨hh,List.contains_iff_mem.mpr member⟩,rfl⟩

#print axioms scope
end ScopeRead

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let f ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := BoundRead.File))
  let source ← IO.FS.readFile (args.drop 1).head!
  let inv ← IO.ofExcept (Lean.Json.parse source >>= Lean.fromJson? (α := ScopeRead.Inventory))
  IO.println (Lean.toJson (ScopeRead.validate f inv)).compress
