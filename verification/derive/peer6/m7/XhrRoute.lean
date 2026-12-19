import AliasSnapshot
namespace XhrRoute
open AliasSnapshot

-- Object identity and dispatch tables are separate.
structure State where
  request : Nat
  tables : Nat → Table

inductive Step where
  | pass
  | replace (id : Nat)
  | change (id : Nat) (op : Edit)

def advance (s : State) : Step → State
  | .pass => s
  | .replace id => {s with request := id}
  | .change id op => {s with tables := fun i => if i = id then edit (s.tables i) op else s.tables i}

def stable (id : Nat) : Step → Bool
  | .pass => true
  | .replace j => id == j
  | .change j e => id != j || !changes dst e

def origin (s : State) := s.tables s.request dst

theorem preserved (s : State) (ok : stable s.request e = true) :
    (advance s e).request = s.request ∧ origin (advance s e) = origin s := by
  cases e with
  | pass => exact ⟨rfl,rfl⟩
  | replace id =>
    simp [stable] at ok
    subst id
    exact ⟨rfl,rfl⟩
  | change id op =>
    simp only [advance,origin]
    refine ⟨trivial,?_⟩
    split
    · rename_i eq
      have h : changes dst op = false := by simpa [stable,eq] using ok
      exact independent (es := [op]) (by simpa using h)
    · rfl

theorem route {steps : List Step} (s : State) (ok : steps.all (stable s.request) = true) :
    origin (steps.foldl advance s) = origin s := by
  induction steps generalizing s with
  | nil => rfl
  | cons e es ih =>
    rw [List.all_cons] at ok
    obtain ⟨hd,tl⟩ := Bool.and_eq_true_iff.mp ok
    obtain ⟨id,keep⟩ := preserved s hd
    rw [List.foldl_cons,ih,keep]
    rwa [id]

theorem boolResult {steps : List Step} {V : Type} {v : V} {api : Nat → V → Prop} {B : V → Prop}
    (contract : ∀ v, api 1 v → B v) (start : origin s = some 1)
    (safe : steps.all (stable s.request) = true)
    (found : origin (steps.foldl advance s) = some d) (ret : api d v) : B v := by
  rw [route _ safe,start] at found
  cases found
  exact contract _ ret
#print axioms boolResult
end XhrRoute

namespace XhrRoute
open AliasSnapshot
structure Path where
  owner : String
  action : String
  helperLine : Nat
  site : Nat
  method : String
  deriving Lean.FromJson, DecidableEq
structure Plan where
  entries : List (String × String)
  rows : List Path
  deriving Lean.FromJson

def connects (p : Path) (s : Site) :=
  p.owner == s.owner && p.site == s.offset && p.method == s.method

def permit (plan : Plan) (s : Site) (effects : Path → Option (List Step)) (id : Nat) :=
  let ps := plan.rows.filter (fun p => connects p s)
  !ps.isEmpty && ps.all (fun p => plan.entries.contains (p.owner,p.action) &&
    (effects p).any (fun es => es.all (stable id)))

theorem everyPath {effects : Path → Option (List Step)}
    (yes : permit plan site effects s.request = true)
    (mem : p ∈ plan.rows) (matchSite : connects p site = true)
    (actual : effects p = some es) :
    origin (es.foldl advance s) = origin s := by
  have h := List.all_eq_true.mp (Bool.and_eq_true_iff.mp yes).2 p
    (List.mem_filter.mpr ⟨mem,matchSite⟩)
  apply route
  simpa [actual] using (Bool.and_eq_true_iff.mp h).2
#print axioms everyPath
end XhrRoute

open XhrRoute AliasSnapshot
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let data ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "xhr.json")) >>= Lean.fromJson? (α := Input))
  let plan ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "routes_xhr.json")) >>= Lean.fromJson? (α := Plan))
  unless plan.rows.length == 12 && data.sites.length == 10 && decide plan.rows.Nodup &&
    plan.rows.all (fun p => data.sites.any (connects p)) do throw (IO.userError "inventory")
  let count := fun (eff : Path → Option (List Step)) =>
    (data.sites.filter fun s => permit plan s eff 0).length
  unless count (fun _ => none) == 0 &&
    count (fun _ => some [.pass,.change 0 (.install src 2)]) == 10 &&
    count (fun _ => some [.change 1 (.erase dst)]) == 10 do throw (IO.userError "baseline")
  for p in plan.rows do
    for change in [none,some [.replace 1],some [.change 0 (.erase dst)]] do
      unless count (fun q => if q = p then change else some [.pass]) == 9 do
        throw (IO.userError "one unsafe path")
