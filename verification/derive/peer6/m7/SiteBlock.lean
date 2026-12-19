import RawViewsCore
import BlockResultCore
open TemplateArgs BoundRead
namespace SiteBlock

structure Site where
  path : String
  offset : Nat
  name : String
  block : Bool
  ids : List Nat
  tail : Option BlockResult.Tail
  deriving Lean.FromJson

def witness (raw name : String) (t : BlockResult.Tail) :=
  BlockResult.check t && t.site.name == name &&
    t.copies.any fun c => c.line == "def " ++ name ++ ": " ++ raw

def accept (f : File) (c : Call) (s : Site) (raw : String) :=
  live f c && RawViews.linked f c raw &&
    match f.origins[c.methodId]? with
    | none => false
    | some o => o.name == s.name &&
      match s.tail with
      | none => !s.block
      | some t => s.block && o.owner == t.site.owner && witness raw s.name t

theorem printed (ok : witness raw name t = true)
    (emit : ViewYield.Emit t.site.yieldSite.path args) :
    ∃ c ∈ t.copies, "def " ++ name ++ ": " ++ raw = BlockResult.render c args t.decoded := by
  obtain ⟨⟨checked,_⟩,copies⟩ := by simpa only [witness,Bool.and_eq_true] using ok
  obtain ⟨c,mem,eq⟩ := List.any_eq_true.mp copies
  exact ⟨c,mem,(beq_iff_eq.mp eq).symm.trans (BlockResult.reprint checked mem emit).1⟩
#print axioms printed
theorem atHost (scope : ScopeRead.validate f inv = true)
    (ok : accept f c s raw = true) (member : host ∈ c.hosts) :
    ∃ (i : Nat) (e : OriginPool.Evidence) (o : OriginPool.Origin), f.pool[i]? = some e ∧ f.origins[c.methodId]? = some o ∧
      e.source = some o ∧ e.entry.methodId = c.methodId ∧
      e.entry.row.host = host ∧ e.entry.row.publicLookup = true ∧
      e.entry.row.effective = some 1 ∧ o.name = s.name ∧
      ∀ t, s.tail = some t → o.owner = t.site.owner ∧ witness raw s.name t = true := by
  obtain ⟨⟨pass,_⟩,src⟩ := by simpa only [accept,Bool.and_eq_true] using ok
  obtain ⟨r,q,_,hr,hq,_,_,links,hosts,_⟩ := ReadFormals.exactReturn scope pass
  obtain ⟨i,_,e,o,hi,ho,same,mid,h,pub,eff⟩ := links host (hosts _ member)
  have key := (Bool.and_eq_true_iff.mp pass).2
  simp only [hr,hq,Bool.and_eq_true,beq_iff_eq] at key
  rw [key.1.1.1.1] at ho mid
  simp only [ho,Bool.and_eq_true,beq_iff_eq] at src
  refine ⟨i,e,o,hi,ho,same,mid,h,pub,eff,src.1,?_⟩
  intro t ht
  have tail := src.2
  simp only [ht,Bool.and_eq_true,beq_iff_eq] at tail
  exact ⟨tail.1.2,tail.2⟩

theorem bind (ok : witness raw name t = true)
    (emit : ViewYield.Emit t.site.yieldSite.path args) :
    BlockCaller.bind t.site.caller.params args = some t.site.caller.locals := by
  have check := (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp ok).1).1
  simp only [BlockResult.check,HelperBind.check,Bool.and_eq_true,beq_iff_eq] at check
  have site := check.1.1.1.1.2
  have y := site.1.1.1.1.1.2
  rw [ViewYield.exactArgs (beq_iff_eq.mp (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp y).1).1) emit,
    site.1.2]
  exact BlockCaller.linked _ site.1.1.1.1.2
#print axioms bind
#print axioms atHost
end SiteBlock

def main (args : List String) : IO Unit := do
  let (f,_,calls,map) ← RawViews.load args
  let txt ← IO.FS.readFile args[5]!
  let sites ← IO.ofExcept (Lean.Json.parse txt >>= Lean.fromJson? (α := List SiteBlock.Site))
  unless sites.length == 88 do throw (IO.userError "inventory")
  let mut counts := []
  for ((call,s),i) in (calls.zip sites).zipIdx do
    let some c := ReadFormals.rebuild call | throw (IO.userError "decode")
    unless live f c do continue
    let some entry := f.decoded[c.idx]? | throw (IO.userError "missing")
    let raw := map.getD entry.key ""
    unless SiteBlock.accept f c s raw do throw (IO.userError s!"mismatch {i}: {s.name}")
    if let some t := s.tail then
      if SiteBlock.accept f c {s with tail := none} raw ||
         SiteBlock.accept f c {s with tail := some {t with plain := false}} raw ||
         SiteBlock.accept f c {s with tail := some {t with copies := []}} raw then
        throw (IO.userError "stale block evidence")
    counts := (if s.block then (if c.hosts.all (s.ids.contains ·) then 2 else 3)
               else if raw == c.signature then 0 else 1)::counts
  IO.println ([0,1,2,3].map counts.count)
  unless [0,1,2,3].map counts.count == [59,1,24,1] do throw (IO.userError "block coverage")
