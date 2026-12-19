import GraphDeps
import OneDirect
open AssocDeps Association

structure Witness extends Association.Fact where
  discriminator : Option String
  deriving Lean.FromJson

def evidence (f : Witness) (i : Nat) : Rule :=
  let site := f.owner ++ "#" ++ f.name
  let tags := f.discriminator.toList.map (GraphDeps.column f.target)
  ⟨i, ["binding:" ++ site,"singleCache","singleCache:" ++ site,"local:" ++ toString i,
       GraphDeps.column f.owner "id",GraphDeps.column f.target f.key] ++ tags, []⟩

theorem requiresCache (h : active live (evidence f i) = true) :
    live "singleCache" = true := by
  exact List.all_eq_true.mp h _ (by simp [evidence])

namespace ReadBack
abbrev Entry := String × String × String × String

def row (f : Association.Fact) (a : Action) : Entry :=
  let args := match a with | .put => "(::" ++ f.target ++ "?)" | _ => "()"
  let ret := match a with
    | .reset => "nil"
    | .get | .put | .reload => "::" ++ f.target ++ "?"
    | _ => "::" ++ f.target
  ("::" ++ f.owner, methodName f.name a, args, ret)

def denotes (c t : String) (v : Val) : Prop :=
  (t = "nil" ∧ v = .missing) ∨
  (t = "::" ++ c ∧ v = .object c) ∨
  (t = "::" ++ c ++ "?" ∧ (v = .object c ∨ v = .missing))

theorem sound {f : Association.Fact} (parsed : List Entry)
    (agree : parsed = (OneDirect.active f).map (row f))
    (decl : a ∈ OneDirect.active f)
    (pre : accepts f.target .nullable old)
    (trace : OneDirect.Trace f.target old es last) (event : (a,v) ∈ es) :
    row f a ∈ parsed ∧ denotes f.target (row f a).2.2.2 v := by
  refine ⟨agree.symm ▸ List.mem_map.mpr ⟨a,decl,rfl⟩,?_⟩
  have h := (OneDirect.allReturns pre trace).2 _ event
  have mem := (List.mem_filter.mp decl).1
  cases a <;> simp [OneDirect.ops] at mem <;>
    simp [OneDirect.permits,result,accepts] at h <;>
    first | exact Or.inl ⟨rfl,h⟩ | exact Or.inr (Or.inl ⟨rfl,h⟩) | exact Or.inr (Or.inr ⟨rfl,h⟩)
#print axioms sound
theorem combined {f : Witness} (fs : List Witness) (parsed : List Entry)
    (agree : parsed = fs.flatMap fun w => (OneDirect.active w.toFact).map (row w.toFact))
    (site : f ∈ fs) (decl : a ∈ OneDirect.active f.toFact)
    (pre : accepts f.target .nullable old)
    (trace : OneDirect.Trace f.target old es last) (event : (a,v) ∈ es) :
    row f.toFact a ∈ parsed ∧ denotes f.target (row f.toFact a).2.2.2 v := by
  obtain ⟨mem,ok⟩ := sound _ rfl decl pre trace event
  rw [agree]
  exact ⟨List.mem_flatMap.mpr ⟨f,site,mem⟩, ok⟩
#print axioms combined
end ReadBack
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let load (α : Type) [Lean.FromJson α] (n : String) : IO α := do
    IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ n ++ ".json")) >>= Lean.fromJson?)
  let prior ← graphRules args
  let entries ← load (List ReadBack.Entry) "single_parsed"
  let witnesses ← load (List Witness) "one"
  let expected := witnesses.flatMap fun f => (OneDirect.active f.toFact).map (ReadBack.row f.toFact)
  unless entries == expected do throw (IO.userError "readback")
  let mut extra := #[]
  for f in witnesses do
    for _ in OneDirect.active f.toFact do
      extra := extra.push (evidence f (1042 + extra.size))
  let rs := prior ++ extra.toList
  let tests ← load (List (List String × List Nat)) "single_tests"
  let mut out := #[]
  for (cut,lost) in tests do
    let some ks := replay rs (fun k => !cut.contains k) | throw (IO.userError "order")
    let absent := (List.range 1119).filter (fun i => !ks.contains i)
    unless absent == lost && ks.length + lost.length == 1119 do throw (IO.userError s!"mismatch {cut}")
    out := out.push absent
  IO.FS.writeFile (dir ++ "single_lost.json") (Lean.toJson out).compress
  IO.println s!"{tests.length} closures"
