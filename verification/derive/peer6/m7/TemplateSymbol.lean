import ScopeCore
open BoundRead
namespace TemplateSymbol

structure Step where
  idx : Nat
  methodId : Nat
  deriving Lean.FromJson

structure Site where
  hosts : List Nat
  arg : String
  path : List Step
  deriving Lean.FromJson

def signature (keys : List String) :=
  "(" ++ String.intercalate " | " (keys.map (":" ++ ·)) ++
  " translation_key) ?{ (?) -> untyped } -> ::ActiveSupport::SafeBuffer"

def matchesStep (f : BoundRead.File) (keys : List String) (s : Site) (step : Step) :=
  match f.rows[step.idx]? with
  | none => false
  | some r =>
    match r.proj.query with
    | none => false
    | some q => r.tags == ["safe"] && step.methodId == q.methodId && s.hosts.all (q.hosts.contains ·) &&
      r.proj.candidate.branches == [signature keys] &&
      decide (f.decoded[step.idx]? = some r.proj.candidate) &&
      !(f.rows.any fun t => decide (r.proj.candidate = t.proj.baseline))

def enabled (f : BoundRead.File) (keys : List String) (s : Site) :=
  !s.hosts.isEmpty && !s.path.isEmpty && keys.contains s.arg && s.path.all (matchesStep f keys s)

theorem applies (ok : ScopeRead.validate f inv = true)
    (live : enabled f keys s = true) (part : step ∈ s.path) (host : k ∈ s.hosts) :
    s.arg ∈ keys ∧ ∃ (r : Row) (q : HostPool.Request) (m : Method), f.rows[step.idx]? = some r ∧ r.proj.query = some q ∧
      q.methodId = step.methodId ∧ k ∈ q.hosts ∧ f.methods[q.methodId]? = some m ∧
      OriginRead.linkedHosts f.origins f.pool q ∧
      ∀ v, Result m.rule v → v = "safe" := by
  simp only [enabled,Bool.and_eq_true] at live
  refine ⟨List.contains_iff_mem.mp live.1.2,?_⟩
  have test := List.all_eq_true.mp live.2 step part
  unfold matchesStep at test
  split at test
  · contradiction
  next r hr =>
    split at test
    · contradiction
    next q hq =>
      simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq] at test
      have member := List.mem_of_getElem? hr
      have diff : ∀ t ∈ f.rows, r.proj.candidate ≠ t.proj.baseline := by
        intro t ht same
        have hit : f.rows.any (fun t : Row => decide (r.proj.candidate = t.proj.baseline)) = true := List.any_eq_true.mpr
          ⟨t,ht,decide_eq_true same⟩
        have bad := test.2
        rw [hit] at bad
        contradiction
      have accepted := (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp
        (Bool.and_eq_true_iff.mp ok).1).1).1
      have eq := of_decide_eq_true (Bool.and_eq_true_iff.mp
        (Bool.and_eq_true_iff.mp accepted).2).1
      have sel := test.1.2
      rw [← eq,List.getElem?_map,hr] at sel
      simp only [Option.map_some,choose,hq] at sel
      cases hm : f.methods[q.methodId]? with
      | none => simp [hm] at sel; exact (diff r member sel.symm).elim
      | some m =>
        simp only [hm] at sel
        split at sel
        next supported =>
          simp only [eligible,Bool.and_eq_true] at supported
          exact ⟨r,q,m,hr,hq,test.1.1.1.1.2.symm,
            List.contains_iff_mem.mp (List.all_eq_true.mp test.1.1.1.2 k host),hm,
            fun _ hk => OriginPool.linked supported.1.1.1 hk,by
              intro v run
              have h := List.contains_iff_mem.mp (List.all_eq_true.mp supported.2 v (bound supported.1.2 run))
              rw [test.1.1.1.1.1] at h
              exact List.mem_singleton.mp h⟩
        next => exact (diff r member (Option.some.inj sel.symm)).elim
def originName (f : BoundRead.File) (step : Step) :=
  f.origins[step.methodId]?.map fun o => (o.owner,o.name)

def route (f : BoundRead.File) (keys : List String) (s : Site) :=
  enabled f keys s && s.path.map (originName f) ==
    [some ("TranslationsHelper","translation_button"),some ("TranslationsHelper","translations_for")]

theorem both (ok : route f keys s = true) :
    ∃ a b, s.path = [a,b] ∧ originName f a = some ("TranslationsHelper","translation_button") ∧
      originName f b = some ("TranslationsHelper","translations_for") := by
  have eq := beq_iff_eq.mp (Bool.and_eq_true_iff.mp ok).2
  cases h : s.path with
  | nil => simp [h] at eq
  | cons a xs =>
    cases xs with
    | nil => simp [h] at eq
    | cons b ys =>
      simp [h] at eq
      exact ⟨a,b,by rw [eq.2.2],eq.1,eq.2.1⟩

#print axioms both
#print axioms applies
end TemplateSymbol

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let f ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := BoundRead.File))
  let raw ← IO.FS.readFile (args.drop 1).head!
  let inv ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := ScopeRead.Inventory))
  let raw ← IO.FS.readFile (args.drop 2).head!
  let (keys,sites) ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson?
    (α := List String × List TemplateSymbol.Site))
  if !ScopeRead.validate f inv then throw (IO.userError "invalid host scope")
  IO.println (Lean.toJson (sites.map (TemplateSymbol.route f keys))).compress
