import Lean.Data.Json
namespace Bridge
structure Slot where
  index : Nat
  proposed : String
  prior : Option String
  deriving Lean.FromJson
structure Group where
  slots : List Slot
  matched : Bool
  dependencies : List String
  deriving Lean.FromJson
structure Input where
  groups : List Group
  withdrawn : List String
  reserved : List Nat
  deriving Lean.FromJson

def compatible (s : Slot) := s.prior.isNone || s.prior == some s.proposed

def eligible (g : Group) (cut : List String) :=
  g.matched && g.slots.all compatible && g.dependencies.all (fun d => !cut.contains d)

def additions (g : Group) (cut : List String) :=
  if eligible g cut then g.slots.filter (fun s => s.prior.isNone) else []

theorem newOnly {g cut s} (ok : s ∈ additions g cut) :
    s.prior = none ∧ g.matched = true ∧
    (∀ q ∈ g.slots, q.prior = none ∨ q.prior = some q.proposed) ∧
    ∀ d ∈ g.dependencies, d ∉ cut := by
  unfold additions at ok
  split at ok
  · rename_i e
    simp [eligible,compatible] at e
    simp at ok
    exact ⟨ok.2,e.1.1,e.1.2,e.2⟩
  · contradiction

theorem withdraw {g : Group} {d cut} (used : d ∈ g.dependencies) (removed : d ∈ cut) :
    additions g cut = [] := by
  have bad : eligible g cut = false := by
    apply Bool.eq_false_iff.mpr
    intro h
    simp [eligible] at h
    exact h.2 d used removed
  simp [additions,bad]

def fresh (a : Input) :=
  (a.groups.flatMap fun g => additions g a.withdrawn).filter fun s => !a.reserved.contains s.index

theorem freshOrigin {a s} (h : s ∈ fresh a) :
    s.index ∉ a.reserved ∧ s.prior = none ∧
    ∃ g ∈ a.groups, s ∈ additions g a.withdrawn := by
  simp [fresh] at h
  obtain ⟨⟨g,hg,hs⟩,hn⟩ := h
  exact ⟨hn,(newOnly hs).1,g,hg,hs⟩

def complete (a : Input) (g : Group) :=
  eligible g a.withdrawn &&
  g.slots.all (fun s => s.prior.isNone && !a.reserved.contains s.index)

def signature (g : Group) := g.slots.map fun s => (s.index, s.proposed)
def projection (a : Input) := (a.groups.filter (complete a)).map signature

theorem projected {a row} (h : row ∈ projection a) :
    ∃ g ∈ a.groups, signature g = row ∧
      (∀ d ∈ g.dependencies, d ∉ a.withdrawn) ∧
      ∀ s ∈ g.slots, s ∈ fresh a := by
  simp only [projection, List.mem_map, List.mem_filter] at h
  obtain ⟨g,⟨hg,hc⟩,he⟩ := h
  simp only [complete, Bool.and_eq_true, List.all_eq_true] at hc
  refine ⟨g,hg,he,?_,?_⟩
  · have ok := hc.1
    simp [eligible] at ok
    exact ok.2
  · intro s hs
    have ok := hc.2 s hs
    apply List.mem_filter.mpr
    refine ⟨List.mem_flatMap.mpr ⟨g,hg,?_⟩,ok.2⟩
    simp only [additions, hc.1, ite_true]
    exact List.mem_filter.mpr ⟨hs,ok.1⟩

#print axioms projected
#print axioms freshOrigin
#print axioms newOnly
#print axioms withdraw
end Bridge
open Lean Bridge
def main (args : List String) : IO Unit := do
  let path :: rest := args | throw (IO.userError "input")
  let a ← IO.ofExcept (fromJson? (α := Input) (← IO.ofExcept (Json.parse (← IO.FS.readFile path))))
  if a.groups.any (fun g => g.matched && g.slots.any (fun s => s.index == 977)) then
    throw (IO.userError "withdrawn frozen join at 977")
  let ids := a.groups.flatMap fun g => g.slots.map Slot.index
  unless ids.length == 133 && decide ids.Nodup && ids.all (· < 1143) do
    throw (IO.userError "wrong cohort")
  match rest with
  | [] => IO.println (toJson ((fresh a).map Slot.index)).compress
  | ["projection"] => IO.println (toJson (projection a)).compress
  | _ => throw (IO.userError "unexpected arguments")
