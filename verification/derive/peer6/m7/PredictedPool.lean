import RawViewsCore
open OriginPool BoundRead
namespace PredictedPool

structure Plan where
  hosts : Array String
  deriving Lean.FromJson

structure Row where
  host : String
  origin : Origin
  deriving DecidableEq

def decode (raw : List Lean.Json) : Except String Row := do
  let [h,m,n,status,o,d,l] := raw | throw "missing fields"
  unless status == Lean.Json.str "match" do throw "not matched"
  return ⟨"::" ++ (← h.getStr?),⟨← m.getStr?, ← n.getStr?, ← o.getStr?,
    ← d.getStr?, ← Lean.fromJson? l⟩⟩

def project (plan : Plan) (origins : Array Origin) (e : Evidence) : Option Row := do
  let host ← plan.hosts[e.entry.row.host]?
  let o ← origins[e.entry.methodId]?
  guard (decide (e.source = some o) && e.entry.row.publicLookup && e.entry.row.effective == some 1)
  return ⟨host,o⟩

def covers (plan : Plan) (rows : List Row) (f : File) :=
  f.pool.toList.all fun e =>
    match project plan f.origins e with
    | none => false
    | some r => rows.contains r

theorem required (ok : covers plan rows f = true) (mem : e ∈ f.pool.toList) :
    ∃ r ∈ rows, project plan f.origins e = some r := by
  have hit := List.all_eq_true.mp ok e mem
  cases eq : project plan f.origins e with
  | none => simp [eq] at hit
  | some r => exact ⟨r,by simpa [eq] using hit,rfl⟩

theorem selected (ok : covers plan rows f = true)
    (scope : ScopeRead.validate f inv = true) (yes : TemplateArgs.live f c = true)
    (mem : host ∈ c.hosts) :
    ∃ (i : Nat) (e : Evidence) (r : Row), f.pool[i]? = some e ∧ e.entry.row.host = host ∧
      e.entry.methodId = c.methodId ∧ r ∈ rows ∧ project plan f.origins e = some r := by
  obtain ⟨r,q,_,hr,hq,_,_,links,hosts,_⟩ := ReadFormals.exactReturn scope yes
  obtain ⟨i,_,e,_,hi,_,_,mid,h,_⟩ := links host (hosts _ mem)
  have key := (Bool.and_eq_true_iff.mp yes).2
  simp only [hr,hq,Bool.and_eq_true,beq_iff_eq] at key
  obtain ⟨row,here,eq⟩ := required ok (e:=e) (by simpa using Array.mem_of_getElem? hi)
  exact ⟨i,e,row,hi,h,mid.trans key.1.1.1.1,here,eq⟩
#print axioms selected
end PredictedPool
open PredictedPool

def main (args : List String) : IO Unit := do
  let read := fun (i : Nat) => IO.FS.readFile (args.drop i).head!
  let raw ← IO.ofExcept (Lean.Json.parse (← read 0) >>= Lean.fromJson? (α := List (List Lean.Json)))
  let rows ← IO.ofExcept (raw.mapM decode)
  let plan ← IO.ofExcept (Lean.Json.parse (← read 1) >>= Lean.fromJson? (α := Plan))
  let f ← IO.ofExcept (Lean.Json.parse (← read 2) >>= Lean.fromJson? (α := File))
  let requiredRows := f.pool.toList.filterMap (project plan f.origins)
  unless rows.length == 1148 && requiredRows.eraseDups.length == 1020 &&
      (rows.map fun r => (r.host,r.origin.owner,r.origin.name)).eraseDups.length == 1148 &&
      covers plan rows f do throw (IO.userError "missing prediction")
  let extra := rows.filter fun r => !requiredRows.contains r
  IO.println (requiredRows.length,extra.length)
  let some first := requiredRows.head? | throw (IO.userError "empty")
  let wrong := {first with origin := {first.origin with digest := "wrong"}}
  let sameTally := wrong :: rows.erase first
  unless sameTally.length == rows.length && !covers plan sameTally f &&
    covers plan requiredRows f do throw (IO.userError "bad coverage control")
