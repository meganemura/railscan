import Lean.Data.Json
namespace Delivery
structure Route where
  origin : String
  deps : List String
deriving Lean.FromJson
structure Slot where
  routes : List Route
  expected : List String
deriving Lean.FromJson

-- Each route stands for one possible normal delivery. A missing dependency
-- cannot silently remove a route and narrow a union.
def accept (cut : List String) (s : Slot) : Bool :=
  !s.routes.isEmpty && s.routes.all (fun r =>
    s.expected.contains r.origin && r.deps.all (fun d => !cut.contains d))

theorem sound {cut s} (ok : accept cut s = true) :
    ∀ r ∈ s.routes, r.origin ∈ s.expected ∧ ∀ d ∈ r.deps, d ∉ cut := by
  simp [accept] at ok
  exact ok.2

theorem revoke {cut s r d} (hr : r ∈ s.routes) (hd : d ∈ r.deps) (hc : d ∈ cut) :
    accept cut s = false := by
  cases h : accept cut s with
  | false => rfl
  | true => exact False.elim ((sound h r hr).2 d hd hc)

-- Filtering does not change element membership. Batch size is unrestricted.
theorem filtered {α : Type} {P : α → Prop} {xs : List α}
    (h : ∀ x ∈ xs, P x) (keep drop : α → Bool) :
    ∀ x ∈ (xs.filter keep).filter (fun y => !drop y), P x := by
  intro x hx
  exact h x (List.mem_filter.mp (List.mem_filter.mp hx).1).1
-- Separately pinned route inventory for the LB notification cohort.
-- Alternative dependency lists must match, including multiplicity.
def inventory : List (List (List String)) :=
  let comment := ["401","history","rest_each"]
  let m := ["active_users","to_a","select"]
  let r := ["story_user","parent_user","set","select"]
  let stable := ["reject","each_identity","stable_class","no_array_escape"]
  [[[ "402" ], ["402","404"], ["402","404"], ["402","404","413"]].map
      (fun path => [comment ++ path]),
   [[comment ++ ["402","404","409"], comment ++ ["402","404","413"]],
    [m,r],[["create","persisted"],["unique_rescue"]],
    [["story_user","set"],["parent_user","set"]],
    [m ++ stable],[r ++ stable ++ ["enumerable_select"]],[m ++ stable ++ ["409"]],
    [["414","history","rest_each"]],[["418","history","rest_each"]],[["recipients","through_user"]]]].flatten.map
    (fun paths => paths.map (· ++ ["dispatch"]))

def origins : List String :=
  List.replicate 5 "::Comment" ++ ["::User","bool","::Set[::User]"] ++
    List.replicate 3 "::Array[::User]" ++ ["::Message","::ModMailMessage","::User"]

def matchesInventory (xs : List Slot) : Bool :=
  decide (xs.map (fun s => s.routes.map Route.deps) = inventory ∧
    xs.map Slot.expected = origins.map (fun t => [t]))

theorem completeRoutes {xs : List Slot} (h : matchesInventory xs = true) :
    xs.map (fun s => s.routes.map Route.deps) = inventory := by
  simp [matchesInventory] at h
  exact h.1
end Delivery
open Lean Delivery
#print axioms completeRoutes
#print axioms sound
#print axioms revoke
#print axioms filtered
def main (args : List String) : IO Unit := do
  let json ← IO.ofExcept (Json.parse (← IO.FS.readFile args.head!))
  let xs ← IO.ofExcept (fromJson? (α := List Slot) json)
  unless matchesInventory xs do throw (IO.userError "route inventory mismatch")
  IO.println (toJson (xs.map fun s => if accept args.tail s then some s.expected else none)).compress
