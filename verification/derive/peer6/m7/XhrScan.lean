import XhrRoute
namespace XhrScan
open AliasSnapshot XhrRoute
abbrev Token := Nat × String
structure FileReport where
  path : String
  sha : String
  lex : List Token
  reads : List Token
  dynamic : List Token
  deriving Lean.FromJson

abbrev Obligation := String × String × Token

def pending (fs : List FileReport) :=
  fs.flatMap fun f => f.dynamic.map fun t => (f.path,f.sha,t)

def matchesSite (s : Site) (f : FileReport) :=
  s.file == f.path && s.sha == f.sha &&
  f.reads.contains (s.offset,"request") && f.reads.contains (s.offset+8,"xhr?")

def clean (fs : List FileReport) (sites : List Site) :=
  fs.all (fun f => decide (f.lex = f.reads)) &&
  sites.all (fun s => fs.any (matchesSite s))

theorem source (ok : clean fs sites = true) (m : s ∈ sites) :
    ∃ f ∈ fs, f.path = s.file ∧ f.sha = s.sha ∧ f.lex = f.reads ∧
    (s.offset,"request") ∈ f.lex ∧ (s.offset+8,"xhr?") ∈ f.lex := by
  obtain ⟨all,each⟩ := Bool.and_eq_true_iff.mp ok
  obtain ⟨f,mf,h⟩ := List.any_eq_true.mp (List.all_eq_true.mp each s m)
  have same := of_decide_eq_true (List.all_eq_true.mp all f mf)
  simp [matchesSite] at h
  exact ⟨f,mf,h.1.1.1.symm,h.1.1.2.symm,same,same.symm ▸ h.1.2,same.symm ▸ h.2⟩

def complete (fs : List FileReport) (proofs : List Obligation) :=
  (pending fs).all proofs.contains

theorem needs (ok : complete fs proofs = true) (m : f ∈ fs) (t : tok ∈ f.dynamic) :
    (f.path,f.sha,tok) ∈ proofs := by
  have inside : (f.path,f.sha,tok) ∈ pending fs := by
    exact List.mem_flatMap.mpr ⟨f,m,List.mem_map.mpr ⟨tok,t,rfl⟩⟩
  simpa using List.all_eq_true.mp ok _ inside
-- The lowering supplies a reason for each dynamic effect or an
-- independently stable operation. Coverage alone is not a proof of safety.
theorem composed {V : Type} {v : V} {api : Nat → V → Prop} {B : V → Prop}
    {s : State} {steps : List Step} {atSite : Obligation → Step → Prop}
    (contract : ∀ x, api 1 x → B x) (start : origin s = some 1)
    (coverage : complete fs proofs = true)
    (lower : ∀ e ∈ steps, stable s.request e = true ∨
      ∃ f ∈ fs, ∃ t ∈ f.dynamic, atSite (f.path,f.sha,t) e)
    (justified : ∀ key ∈ proofs, ∀ e, atSite key e → stable s.request e = true)
    (found : origin (steps.foldl advance s) = some d) (ret : api d v) : B v := by
  apply boolResult contract start _ found ret
  apply List.all_eq_true.mpr
  intro e m
  rcases lower e m with h|⟨f,mf,t,mt,loc⟩
  · exact h
  · exact justified _ (needs coverage mf mt) e loc
#print axioms composed
#print axioms source
#print axioms needs
end XhrScan

open XhrScan AliasSnapshot
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let data ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "xhr.json")) >>= Lean.fromJson? (α := Input))
  let fs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "xhr_scan.json")) >>= Lean.fromJson? (α := List FileReport))
  let obligations := pending fs
  unless fs.length == 136 && decide (fs.map FileReport.path).Nodup &&
      data.sites.length == 10 && clean fs data.sites &&
      obligations.length == 8 && !complete fs [] && complete fs obligations do throw (IO.userError "scope")
  for t in obligations do
    if complete fs (obligations.erase t) then throw (IO.userError "missed effect")
  for f in fs do
    let changed := fs.map fun g => if f.path == g.path then {g with lex := (0,"request=")::g.lex} else g
    if clean changed data.sites then throw (IO.userError "writer")
