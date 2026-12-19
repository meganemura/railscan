import RequestCore
open TemplateArgs
namespace ReadFormals

structure Schema where
  slots : List Slot := []
  required : List String := []
  rest : Option String := none
  keywords : Bool := false

def ident (s : String) : Bool :=
  !s.isEmpty && s.toList.all fun c => c.isAlpha || c == '_'

def atom (s : String) : Bool :=
  ["bool","nil","::Symbol","::String","::Leaf","::Book","::Page","::Section","::Picture",
    "::Leaf::ActiveRecord_Relation","singleton(::Page)","singleton(::Picture)",
    "singleton(::Section)"].contains s || (s.startsWith ":" && ident (s.drop 1).toString)

def domain (s : String) : Option (List String) := do
  if s == "::oauth_request_value" then return RequestSearch.tags
  if s == "::String?" then return ["::String","nil"]
  let parts := s.splitOn " | "
  guard (parts.all atom)
  return parts

def add (a : Schema) (s : String) : Option Schema := do
  guard a.rest.isNone
  if s.startsWith "**" then
    let raw := (s.drop 2).toString
    let t ← if (domain raw).isSome || raw == "untyped" then some raw else do
      let parts := raw.splitOn " "
      guard (ident (← parts.getLast?))
      pure (String.intercalate " " parts.dropLast)
    guard (t == "untyped" || (domain t).isSome)
    return {a with rest := some t}
  let (key,ty,optional,kw) ← match s.splitOn ": " with
    | [key,t] => do
      let opt := key.startsWith "?"
      let name := if opt then (key.drop 1).toString else key
      guard (ident name)
      pure (name,t,opt,true)
    | [_] => do
      guard (!a.keywords)
      let parts := s.splitOn " "
      guard (ident (← parts.getLast?))
      pure (toString a.slots.length,String.intercalate " " parts.dropLast,false,false)
    | _ => none
  guard (!(a.slots.map Slot.key).contains key)
  let ts ← domain ty
  return {a with slots := a.slots ++ [⟨key,ts⟩], keywords := kw, required := if optional then a.required else a.required ++ [key]}

def parse (signature : String) : Option Schema := do
  let [front,result] := signature.splitOn ") ?{ (?) -> untyped } -> " | none
  guard (front.startsWith "(" && ["::String","::String?","bool","::ActiveSupport::SafeBuffer",
    "::ActiveSupport::SafeBuffer?"].contains result)
  let args := (front.drop 1).toString
  if args.isEmpty then return {}
  (args.splitOn ", ").foldlM add {}

def rebuild (c : Call) : Option Call := do
  let a ← parse c.signature
  let extra := (c.actual.map Slot.key).filter fun k => !(a.slots.map Slot.key).contains k
  let slots ← extra.mapM fun k => do
    guard (ident k)
    let ts ← domain (← a.rest)
    pure (Slot.mk k ts)
  return {c with formal := a.slots ++ slots, required := a.required}

def checked (f : BoundRead.File) (c : Call) :=
  match rebuild c with
  | some d => live f d
  | none => false

theorem actualEq (read : rebuild c = some d) : d.actual = c.actual := by
    unfold rebuild at read
    simp only [bind, Option.bind] at read
    split at read <;> try contradiction
    dsimp only at read
    split at read <;> simp [pure, Pure.pure] at read <;> cases read <;> rfl

theorem independent (f : BoundRead.File) (c : Call) (bad : List Slot) (missing : List String) :
    checked f {c with formal := bad, required := missing} = checked f c := by
  rfl

theorem sound (ok : checked f c = true) (arg : a ∈ c.actual) (value : v ∈ a.tags) :
    ∃ d, rebuild c = some d ∧ ∃ p ∈ d.formal, a.key = p.key ∧ v ∈ p.tags := by
  unfold checked at ok
  split at ok
  next d h =>
    have same := actualEq h
    exact ⟨d,h,admitted ok (by rw [same]; exact arg) value⟩
  next => contradiction
#print axioms sound
#print axioms independent
theorem required (ok : checked f c = true) (read : rebuild c = some d)
    (needed : k ∈ d.required) : ∃ a ∈ c.actual, a.key = k := by
  simp [checked,read] at ok
  have same := actualEq read
  rw [← same]
  exact supplied ok needed

def mutants (c : Call) : List Call :=
  match rebuild c with
  | none => []
  | some d =>
    let missing := d.required.map fun k => {c with actual := c.actual.filter (·.key != k), required := []}
    let wrong := c.actual.map fun a =>
      {c with actual := c.actual.map fun b => if a.key == b.key then {b with tags := ["::Foreign"]} else b}
    let repeated := c.actual.map fun a => {c with actual := a::c.actual}
    let extra := Slot.mk "99" ["::String"]
    {c with actual := extra::c.actual, formal := extra::c.formal} ::
      missing ++ wrong ++ repeated

#print axioms required
open BoundRead
theorem exactReturn (scope : ScopeRead.validate f inv = true) (ok : live f c = true) :
    ∃ r q m, f.rows[c.idx]? = some r ∧ r.proj.query = some q ∧
      f.methods[c.methodId]? = some m ∧ f.origins[c.methodId]? = some m.source ∧
      OriginRead.linkedHosts f.origins f.pool q ∧ (∀ h ∈ c.hosts, h ∈ q.hosts) ∧
      f.decoded[c.idx]? = some r.proj.candidate ∧
      r.proj.candidate.branches = [c.signature] ∧
      ReturnRead.parse r.proj.candidate = some r.tags ∧
      ∀ v, Result m.rule v → v ∈ r.tags := by
  have ret := (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp
    (Bool.and_eq_true_iff.mp scope).1).1).1
  obtain ⟨validRows,acc⟩ := Bool.and_eq_true_iff.mp ret
  have eq := of_decide_eq_true (Bool.and_eq_true_iff.mp acc).1
  have hit := (Bool.and_eq_true_iff.mp ok).2
  cases hr : f.rows[c.idx]? with
  | none => simp [hr] at hit
  | some r =>
    cases hq : r.proj.query with
    | none => simp [hr,hq] at hit
    | some q =>
      simp only [hr,hq,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq] at hit
      obtain ⟨⟨⟨⟨mid,hosts⟩,sig⟩,decoded⟩,notBase⟩ := hit
      have mem := List.mem_of_getElem? hr
      have parse := List.all_eq_true.mp validRows r mem
      simp [ReturnRead.validRow,hq] at parse
      have diff : r.proj.candidate ≠ r.proj.baseline := by
        intro same
        have anyHit : (f.rows.any fun t => decide (r.proj.candidate = t.proj.baseline)) = true :=
          List.any_eq_true.mpr ⟨r,mem,by simp [same]⟩
        simp [anyHit] at notBase
      have chosen := decoded
      rw [← eq,List.getElem?_map,hr] at chosen
      simp [choose,hq] at chosen
      cases hm : f.methods[q.methodId]? with
      | none => simp [hm,Ne.symm diff] at chosen
      | some m =>
        have yes : eligible f r q m = true := by
          by_cases h : eligible f r q m = true
          · exact h
          simp [hm,h,Ne.symm diff] at chosen
        simp only [eligible,Bool.and_eq_true,decide_eq_true_eq] at yes
        refine ⟨r,q,m,rfl,hq,mid ▸ hm,mid ▸ yes.1.1.2,
          fun _ hk => OriginPool.linked yes.1.1.1 hk,?_,decoded,sig,parse,?_⟩
        · exact fun _ hk => List.contains_iff_mem.mp (List.all_eq_true.mp hosts _ hk)
        · exact fun _ run => List.contains_iff_mem.mp (List.all_eq_true.mp yes.2 _ (bound yes.1.2 run))
#print axioms exactReturn
end ReadFormals
open ReadFormals TemplateReaderPath
def main (args : List String) : IO Unit := do
  let read := fun (i : Nat) => IO.FS.readFile (System.FilePath.mk (args.drop i).head!)
  let f ← IO.ofExcept (Lean.Json.parse (← read 0) >>= Lean.fromJson? (α := BoundRead.File))
  let inv ← IO.ofExcept (Lean.Json.parse (← read 1) >>= Lean.fromJson? (α := ScopeRead.Inventory))
  let b ← IO.ofExcept (Lean.Json.parse (← read 2) >>= Lean.fromJson? (α := Bundle))
  let calls := b.calls.mapIdx fun i c =>
    if [28,29].contains i then RequestSearch.widen c else
    match b.checks.find? (fun q => q.idx == i) with
    | some q => enrich c b.edges q.paths
    | none => c
  unless ScopeRead.validate f inv && b.checks.all (accept f b) && calls.length == 88 do
    throw (IO.userError "invalid scope")
  let bad := calls.zipIdx.filterMap fun (c,i) =>
    if (rebuild c).isNone || checked f c != live f c then some i else none
  IO.println bad
  let lost := calls.zipIdx.filterMap fun (c,i) => if checked f c then none else some i
  IO.println lost
  unless bad.isEmpty && lost == [31,32,33] do throw (IO.userError "input mismatch")
  let negative := (calls.filter (checked f)).flatMap mutants
  unless negative.all (fun c => !checked f c) do throw (IO.userError "mutant passed")
  IO.println negative.length
  let rows := f.rows.filter fun r => r.proj.query.isSome
  let schemas := rows.filterMap fun r => r.proj.candidate.branches.head? >>= ReadFormals.parse
  unless rows.length == 483 && schemas.length == 439 do throw (IO.userError "coverage drift")
  IO.println (rows.length,schemas.length,(schemas.filter fun s => s.rest != some "untyped").length)
