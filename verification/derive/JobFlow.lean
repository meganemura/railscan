import Lean.Data.Json
namespace JobFlow

structure Builder where
  parameters : String
  mergeHash : Bool
  aliasBuild : Bool
  noHooks : Bool
  target : String
  deriving Lean.FromJson

def singular (model : String) : Option Builder → Bool
| none => true
| some b => b.parameters == "::ActionController::Parameters" &&
    b.mergeHash && b.aliasBuild && b.noHooks && b.target == model

theorem shape {model b} (h : singular model (some b) = true) :
    b.parameters = "::ActionController::Parameters" ∧ b.mergeHash = true ∧
    b.aliasBuild = true ∧ b.noHooks = true ∧ b.target = model := by
  simpa [singular,and_assoc] using h

structure Edge where
  builder : Option Builder
  site : Nat
  model : String
  deps : List String
  deriving Lean.FromJson

structure Job where
  sites : List Nat
  edges : List Edge
  model : String
  eachRest : Bool
  deriving Lean.FromJson

def available (cut deps : List String) :=
  deps.all fun d => !cut.contains d

def ready (j : Job) (cut : List String) :=
  !j.sites.isEmpty && decide j.sites.Nodup && j.edges.map Edge.site == j.sites &&
  (j.edges.all fun e => (e.model == j.model && available cut e.deps) && (singular e.model e.builder && (e.deps.contains "builder_boot" == e.builder.isSome))) &&
  available cut ["closed_calls","dispatch","global_id"]

theorem coverage {j cut} (h : ready j cut = true) :
    (∀ d ∈ ["closed_calls","dispatch","global_id"], d ∉ cut) ∧
    ∀ i ∈ j.sites, ∃ e ∈ j.edges, e.site = i ∧ e.model = j.model ∧
      (∀ d ∈ e.deps, d ∉ cut) ∧ singular e.model e.builder = true := by
  simp [ready,available] at h
  constructor
  · simpa using h.2
  intro i hi
  rw [← h.1.1.2] at hi
  obtain ⟨e,he,rfl⟩ := List.mem_map.mp hi
  have t := h.1.2 e he
  exact ⟨e,he,rfl,t.1.1,t.1.2,t.2.1⟩

def arrayReady (j : Job) (cut : List String) :=
  ready j cut && j.eachRest && available cut ["array_each","no_escape","stable_elements"]

-- A normal Array#each exit returns its receiver. The element class
-- invariant is a separate premise, even when receiver identity is preserved.
theorem restBound {j cut} (h : arrayReady j cut = true)
    {α : Type} (tag : α → String) (xs ys : List α)
    (origins : ∀ v ∈ xs, ∃ e ∈ j.edges, tag v = e.model)
    (stable : ∀ v ∈ ys, ∃ w ∈ xs, tag v = tag w) :
    ∀ v ∈ ys, tag v = j.model := by
  simp only [arrayReady,Bool.and_eq_true] at h
  have ok := h.1.1
  simp only [ready,Bool.and_eq_true,List.all_eq_true,beq_iff_eq] at ok
  intro v hv
  obtain ⟨w,hw,eq⟩ := stable v hv
  obtain ⟨e,he,et⟩ := origins w hw
  exact eq.trans (et.trans (ok.1.2 e he).1.1)

#print axioms shape
#print axioms coverage
#print axioms restBound
end JobFlow

open Lean JobFlow
def main (args : List String) : IO Unit := do
  let file :: cut := args | throw (IO.userError "jobs")
  let jobs ← IO.ofExcept (fromJson? (α := List Job) (← IO.ofExcept (Json.parse (← IO.FS.readFile file))))
  IO.println (toJson (jobs.map fun j => (ready j cut,arrayReady j cut))).compress
