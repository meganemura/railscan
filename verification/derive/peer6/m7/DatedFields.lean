import DatedCore
open DatedDocument
namespace DatedFields

def Text (v : Value) := ∃ s, v = .atom (.text s)
def Texts (xs : List Value) := ∀ x ∈ xs, Text x

structure Fields where
  name : Value
  hosts : List Value
  path : Value
  attributes : Option (List Value)

def Record (r : Fields) :=
  Text r.name ∧ Texts r.hosts ∧ Text r.path ∧
    ∀ xs, r.attributes = some xs → Texts xs

-- Only normal outcomes are related. No bound on the number of temporal
-- components or on iterations reaching the post-filter.
inductive Mapped (f : Value → Value → Prop) : List Value → List Value → Prop
  | nil : Mapped f [] []
  | cons : f x y → Mapped f xs ys → Mapped f (x::xs) (y::ys)

theorem outputs (api : ∀ x y, f x y → Text y) (run : Mapped f xs ys) : Texts ys := by
  induction run with
  | nil => intro _ h; cases h
  | cons step _ ih =>
    intro v h
    rcases List.mem_cons.mp h with rfl|tail
    · exact api _ _ step
    · exact ih v tail

structure Contracts where
  down : Value → Value → Prop
  stringify : Value → Value → Prop
  canonical : Value → Value → Prop
  downText : ∀ x y, down x y → Text y
  stringText : ∀ x y, stringify x y → Text y
  pathText : ∀ x y, canonical x y → y ≠ .atom .nil → Text y

-- Successful record branch. A non-nil path and nonempty filtered hosts
-- are consequences required from the two guards in the source.
structure RecordExit (api : Contracts) (r : Fields) where
  rawHosts : List Value
  mapped : List Value
  hostRun : Mapped api.down rawHosts mapped
  selected : ∀ x ∈ r.hosts, x ∈ mapped
  nonempty : r.hosts ≠ []
  rawName : Value
  nameRun : api.stringify rawName r.name ∨ r.hosts.head? = some r.name
  rawPath : Value
  pathRun : api.canonical rawPath r.path
  pathOk : r.path ≠ .atom .nil
  attrs : ∀ xs, r.attributes = some xs → ∃ raw, Mapped api.stringify raw xs

theorem normal (run : RecordExit api r) : Record r := by
  have hosts : Texts r.hosts := fun x h => outputs api.downText run.hostRun x (run.selected x h)
  refine ⟨?_,hosts,api.pathText _ _ run.pathRun run.pathOk,?_⟩
  · rcases run.nameRun with named|first
    · exact api.stringText _ _ named
    · exact hosts _ (List.mem_of_mem_head? first)
  · intro xs h
    obtain ⟨raw,mapped⟩ := run.attrs xs h
    exact outputs api.stringText mapped

theorem builds {provider : α → Prop} (api : Contracts) (normalize : Value → Option Fields)
    (step : ∀ x y, normalize x = some y → Nonempty (RecordExit api y))
    (make : Fields → α) (ctor : ∀ y, Record y → provider (make y))
    (mem : v ∈ ((coerce convert entries).filterMap normalize).map make) :
    provider v := by
  obtain ⟨y,hy,rfl⟩ := List.mem_map.mp mem
  obtain ⟨x,_,ok⟩ := List.mem_filterMap.mp hy
  obtain ⟨run⟩ := step x y ok
  exact ctor _ (normal run)
#print axioms normal
#print axioms builds
end DatedFields

namespace DatedFields

-- A callback trace forgets the input values. This is intentional: output
-- membership only requires evidence for each value actually retained.
inductive Batch (api : Contracts) (ctor : Fields → α → Prop) : List α → Prop
  | empty : Batch api ctor []
  | retain : RecordExit api row → ctor row obj → Batch api ctor xs → Batch api ctor (obj::xs)

theorem batch {provider : α → Prop} (created : ∀ row obj, Record row → ctor row obj → provider obj)
    (trace : Batch api ctor xs) : ∀ obj ∈ xs, provider obj := by
  induction trace with
  | empty => simp
  | retain exit make _ ih =>
    intro obj h
    rcases List.mem_cons.mp h with rfl|rest
    · exact created _ _ (normal exit) make
    · exact ih _ rest

inductive Cache (api : Contracts) (ctor : Fields → α → Prop) : Option (List α) → Prop
  | cold : Cache api ctor none
  | replace : Cache api ctor prior → Batch api ctor xs → Cache api ctor (some xs)
  | hit : Cache api ctor (some xs) → Cache api ctor (some xs)

theorem cached {provider : α → Prop} (created : ∀ row obj, Record row → ctor row obj → provider obj)
    (trace : Cache api ctor (some xs)) : ∀ obj ∈ xs, provider obj := by
  generalize eq : some xs = current at trace
  induction trace with
  | cold => cases eq
  | replace _ made _ => cases eq; exact batch created made
  | hit _ ih => exact ih eq
#print axioms cached
end DatedFields
