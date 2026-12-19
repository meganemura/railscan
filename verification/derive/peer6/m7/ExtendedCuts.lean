import OwnerEffects
namespace ExtendedCuts
open OwnerEffects OwnerClosure ClosureFilter Bundle

def binding (ns : List Node) (keys : List String) (links : List Link) (cut : List String) :=
  decide (ns.map Node.key = keys) &&
  ns.all (fun n =>
    n.live == !cut.contains n.key &&
    decide (n.deps = ((links.filter (·.1 == n.key)).map Prod.snd)))

theorem exactLive (ok : binding ns keys links cut = true) (m : n ∈ ns) :
    n.live = true ↔ n.key ∉ cut := by
  have h := List.all_eq_true.mp (Bool.and_eq_true_iff.mp ok).2 n m
  simp at h
  simp [h.1]

theorem exactEdges (ok : binding ns keys links cut = true) (m : n ∈ ns) :
    d ∈ n.deps ↔ (n.key,d) ∈ links := by
  have h := List.all_eq_true.mp (Bool.and_eq_true_iff.mp ok).2 n m
  rw [of_decide_eq_true (Bool.and_eq_true_iff.mp h).2]
  simp

def supported (keys : List String) (links : List Link) (cut : List String) (k : String) :=
  k ∈ keys ∧ ∀ d, Reaches links k d → d ∉ cut

theorem allSafe (b : binding ns keys links cut = true)
    (total : ∀ l ∈ links, l.2 ∈ keys) :
    Closed ns (supported keys links cut) := by
  intro n mn good
  refine ⟨(exactLive b mn).mpr (good.2 _ .here),?_⟩
  intro d mem
  have link := (exactEdges b mn).mp mem
  have inside : d ∈ keys := total _ link
  have kin := inside
  rw [← of_decide_eq_true (Bool.and_eq_true_iff.mp b).1] at kin
  obtain ⟨u,mu,eq⟩ := List.mem_map.mp kin
  refine ⟨u,mu,eq,?_⟩
  rw [eq]
  exact ⟨inside,fun x path => good.2 x (.step link path)⟩

theorem iffRetained {m : Member} {s : Scenario}
    (b : binding s.nodes keys links s.taint = true)
    (total : ∀ l ∈ links, l.2 ∈ keys)
    (v : respects s.nodes links s.taint = true)
    (c : accepted s.nodes orig s.actual = true)
    (mem : m ∈ orig) (owner : m.owner = "::Search") (known : m.name ∈ keys) :
    m ∈ s.actual ↔ ∀ d, Reaches links m.name d → d ∉ s.taint := by
  constructor
  · exact fun row _ p => outputSafe v c row owner p
  · intro h
    have k := known
    rw [← of_decide_eq_true (Bool.and_eq_true_iff.mp b).1] at k
    obtain ⟨n,mn,eq⟩ := List.mem_map.mp k
    apply retained c (allSafe b total) n mn _ mem eq.symm
    rw [eq]
    exact ⟨known,h⟩
#print axioms iffRetained
end ExtendedCuts

open ExtendedCuts OwnerEffects Bundle
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let suite ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "extended_effects.json")) >>= Lean.fromJson? (α := Suite))
  let original ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "extended_members.json")) >>= Lean.fromJson? (α := Input))
  let first :: _ := suite.cases | throw (IO.userError "empty")
  let keys := first.nodes.map OwnerClosure.Node.key
  let links := suite.calls ++ suite.reads ++ suite.writes
  let names := (original.output.filter (·.owner == "::Search")).map Member.name
  let cuts := [[]] ++ keys.map (fun k => [k]) ++ [["page","@q"],"page" :: keys.filter (·.startsWith "@")]
  unless original.parts.map List.length == [30,22,5,11] && Bundle.valid original.parts original.output &&
    keys.length == 32 && names.length == 23 && names.all keys.contains &&
    links.length == 76 && links.all (fun l => keys.contains l.1 && keys.contains l.2) &&
    cuts == suite.cases.map Scenario.taint do throw (IO.userError "inventory")
  for s in suite.cases do
    unless binding s.nodes keys links s.taint && respects s.nodes links s.taint &&
      ClosureFilter.accepted s.nodes original.output s.actual do throw (IO.userError s.name)
    for n in s.nodes do
      let changed := s.nodes.map fun x => if x.key == n.key then {x with live := !x.live} else x
      if binding changed keys links s.taint then throw (IO.userError "lost cut")
