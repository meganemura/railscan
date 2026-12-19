import SiteBlockCore
open TemplateArgs BoundRead
namespace SiteContract

def verify (f : File) (inv : ScopeRead.Inventory) (c : Call) (s : SiteBlock.Site) (raw : String) :=
  ScopeRead.validate f inv &&
  match ReadFormals.rebuild c with
  | none => false
  | some d => SiteBlock.accept f d s raw

def Contract (f : File) (c : Call) (s : SiteBlock.Site) (raw : String) :=
  ∃ d m ts, ReadFormals.rebuild c = some d ∧
    d.hosts = c.hosts ∧ d.methodId = c.methodId ∧ d.signature = c.signature ∧
    (∃ args block res, RawViews.splitSig raw = some (args,block,res) ∧ block ≠ "" ∧
      c.signature = args ++ ") ?{ (?) -> untyped } -> " ++ res) ∧
    (∀ k ∈ d.required, ∃ a ∈ c.actual, a.key = k) ∧
    (∀ a ∈ c.actual, ∀ v ∈ a.tags, ∃ p ∈ d.formal, a.key = p.key ∧ v ∈ p.tags) ∧
    (∀ h ∈ d.hosts, ∃ (i : Nat) (e : OriginPool.Evidence) (o : OriginPool.Origin),
      f.pool[i]? = some e ∧ f.origins[d.methodId]? = some o ∧
      e.source = some o ∧ e.entry.methodId = d.methodId ∧ e.entry.row.host = h ∧
      e.entry.row.publicLookup = true ∧ e.entry.row.effective = some 1 ∧
      o.name = s.name ∧
      ∀ t, s.tail = some t → o.owner = t.site.owner ∧ SiteBlock.witness raw s.name t = true) ∧
    f.methods[d.methodId]? = some m ∧ RawViews.result raw = some ts ∧
    ∀ v, Result m.rule v → v ∈ ts

theorem stable (read : ReadFormals.rebuild c = some d) :
    d.hosts = c.hosts ∧ d.methodId = c.methodId ∧ d.signature = c.signature := by
  unfold ReadFormals.rebuild at read
  simp only [bind, Option.bind] at read
  split at read <;> try contradiction
  dsimp only at read
  split at read <;> simp [pure, Pure.pure] at read <;> cases read <;> simp

theorem verified (ok : verify f inv c s raw = true) : Contract f c s raw := by
  obtain ⟨scope,pass⟩ := Bool.and_eq_true_iff.mp ok
  cases read : ReadFormals.rebuild c with
  | none => simp [read] at pass
  | some d =>
    have site : SiteBlock.accept f d s raw = true := by simpa [read] using pass
    obtain ⟨liveD,link⟩ := Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp site).1
    have chk : ReadFormals.checked f c = true := by simp [ReadFormals.checked,read,liveD]
    obtain ⟨m,ts,hm,hres,safe⟩ := RawViews.atSite scope liveD link
    obtain ⟨hosts,mid,sig⟩ := stable read
    have comp : RawViews.compatible d.signature raw = true := by
      unfold RawViews.linked at link
      split at link
      · exact (Bool.and_eq_true_iff.mp link).1
      · contradiction
    rw [sig] at comp
    refine ⟨d,m,ts,read,hosts,mid,sig,RawViews.argumentsAgree comp,fun _ h => ReadFormals.required chk read h,?_,
      fun _ h => SiteBlock.atHost scope site h,hm,hres,safe⟩
    intro a arg v tag
    rw [← ReadFormals.actualEq read] at arg
    exact admitted liveD arg tag
#print axioms verified
end SiteContract
