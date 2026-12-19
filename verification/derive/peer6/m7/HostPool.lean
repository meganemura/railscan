import HostCore
open HostEvidence
namespace HostPool

structure Record where
  methodId : Nat
  row : Row
  deriving Lean.FromJson

structure Request where
  methodId : Nat
  hosts : List Nat
  refs : List Nat
  deriving Lean.FromJson

def selectRow (pool : Array Record) (methodId idx : Nat) : Option Row := do
  let entry ← pool[idx]?
  if entry.methodId != methodId then none else
    return entry.row

def check (pool : Array Record) (q : Request) :=
  match q.refs.mapM (selectRow pool q.methodId) with
  | none => false
  | some rows => valid ⟨q.hosts, rows, 1⟩

theorem origin {refs : List Nat} {rows : List Row}
    (ok : refs.mapM (selectRow pool methodId) = some rows)
    (mem : r ∈ rows) :
    ∃ i ∈ refs, ∃ e, pool[i]? = some e ∧ e.methodId = methodId ∧ e.row = r := by
  induction refs generalizing rows with
  | nil => change some [] = some rows at ok; cases ok; cases mem
  | cons i is ih =>
    cases head : selectRow pool methodId i with
    | none => simp [List.mapM_cons,head] at ok
    | some a =>
      cases tail : is.mapM (selectRow pool methodId) with
      | none => simp [List.mapM_cons,head,tail] at ok
      | some rest =>
        simp [List.mapM_cons,head,tail] at ok
        subst rows
        rcases List.mem_cons.mp mem with eq|m
        · subst r
          cases h : pool[i]? with
          | none => simp [selectRow,h] at head
          | some e =>
            refine ⟨i,by simp,e,h,?_⟩
            by_cases he : e.methodId = methodId
            · simp [selectRow,h,he] at head
              exact ⟨he,head⟩
            · simp [selectRow,h,he] at head
        · obtain ⟨j,hj,e,he⟩ := ih tail m
          exact ⟨j,List.mem_cons_of_mem i hj,e,he⟩

theorem exactHost {q : Request} (ok : check pool q = true) (mem : k ∈ q.hosts) :
    ∃ i ∈ q.refs, ∃ e, pool[i]? = some e ∧ e.methodId = q.methodId ∧
      e.row.host = k ∧ e.row.publicLookup = true ∧ e.row.effective = some 1 := by
  unfold check at ok
  split at ok
  · contradiction
  next rows success =>
    obtain ⟨r,hr,h⟩ := covered ok mem
    obtain ⟨i,hi,e,he,hm,eq⟩ := origin success hr
    exact ⟨i,hi,e,he,hm,eq.symm ▸ h⟩

#print axioms exactHost
end HostPool

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let (pool,queries) ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson?
    (α := Array HostPool.Record × List HostPool.Request))
  IO.println (Lean.toJson (queries.map (HostPool.check pool))).compress
