import Rename
import RouteCall

namespace AppRBS
open Sigfactory.RouteCall

-- A snapshot ID binds source, lock, definition environment and event history.
-- The evidence producer must justify completeness independently of observations.
structure Scope where
  generation : Option String
  environment : Bool
  producer : Bool
  history : Bool
  coverage : Bool
  lexical : Bool
  deriving DecidableEq

def closed (atId : String) (s : Scope) :=
  !atId.isEmpty && s.generation == some atId && s.environment && s.producer &&
  s.history && s.coverage && s.lexical

inductive Effect where
  | keep | invalidate | unknown
  deriving DecidableEq

structure Factory where
  model : String
  stockStrategy : Bool
  defaultCtor : Bool
  stockNew : Bool
  traitsResolved : Bool
  saveBang : Bool
  suffix : List Effect
  keyEffects : List Effect

-- Public contract on normal return. Each effect is relative to the same object.
def run : List Effect → Option Bool → Option Bool
  | [], x => x
  | .keep :: xs, x => run xs x
  | .invalidate :: xs, _ => run xs (some false)
  | .unknown :: xs, _ => run xs none

def persisted (f : Factory) : Option String :=
  if f.stockStrategy && f.defaultCtor && f.stockNew && f.traitsResolved &&
     f.saveBang && run f.suffix (some true) == some true then some f.model else none

-- A key guarantee also requires the initial key contract. Persistence
-- alone does not establish non-nullness, even with an ordinary save.
def create (f : Factory) (initialKey : Bool) : Option String :=
  if initialKey && run f.keyEffects (some true) == some true then persisted f else none

theorem saved {f m} (h : persisted f = some m) :
    f.stockStrategy ∧ f.defaultCtor ∧ f.stockNew ∧ f.traitsResolved ∧
    f.saveBang ∧ run f.suffix (some true) = some true ∧ f.model = m := by
  unfold persisted at h
  split at h
  · rename_i ok
    simp only [Bool.and_eq_true, beq_iff_eq] at ok
    exact ⟨ok.1.1.1.1.1, ok.1.1.1.1.2, ok.1.1.1.2, ok.1.1.2, ok.1.2, ok.2, Option.some.inj h⟩
  · contradiction

theorem keyed {f init m} (h : create f init = some m) :
    init ∧ run f.keyEffects (some true) = some true ∧ persisted f = some m := by
  unfold create at h
  split at h
  · rename_i ok
    simp at ok
    exact ⟨ok.1,ok.2,h⟩
  · contradiction

-- An arbitrary caller block contributes an unknown suffix. Use this
-- check only for persisted results with a mandatory non-null primary key.
theorem arbitraryBlock (f : Factory) (init : Bool) :
    create {f with keyEffects := [.unknown]} init = none := by
  cases init <;> rfl

def route (start : Kind) (ops : List Op) : Option String :=
  if infer start ops = some .string then some "::String" else none

theorem routeResult {V : Type} (has : V → Kind → Prop) (fires : V → Op → V → Prop)
    (api : ∀ v op w k r, fires v op w → has v k → next? k op = some r → has w r)
    {x z ops start m} (exec : Calls fires x ops z) (init : has x start)
    (h : route start ops = some m) : m = "::String" ∧ has z .string := by
  unfold route at h
  split at h
  · rename_i ok
    exact ⟨(Option.some.inj h).symm, sound has fires api exec _ _ init ok⟩
  · contradiction

-- Check each conclusion independently. none is an unresolved alternative.
def agrees (out : String) (xs : List (Option String)) :=
  !xs.isEmpty && xs.all (· == some out)

theorem origins {S : Type} {seed : S → Option String → Prop} {dep : S → S → Prop}
    {domain : S → Prop} {xs : S → List (Option String)} {rank : S → Option String → Nat}
    (cert : FormalOrigins.Check seed dep domain (fun s v => v ∈ xs s) rank)
    {s out} (inside : domain s) (ok : agrees out (xs s) = true) :
    ∀ v, FormalOrigins.Reaches seed dep s v ↔ v = some out := by
  simp [agrees,List.all_eq_true] at ok
  intro v
  rw [← FormalOrigins.exact_origin cert inside]
  refine ⟨ok.2 v, ?_⟩
  obtain ⟨a,ha⟩ := List.exists_mem_of_ne_nil _ ok.1
  intro e
  rwa [e, ← ok.2 a ha]

def checks (epoch : String) (scope : Scope) (out : String) (xs : List (Option String)) :=
  closed epoch scope && agrees out xs

def edit {n} (epoch : String) (typeScope lookupScope : Scope)
    (out : String) (xs : List (Option String)) (target : Nat) (src dst : String)
    (sites : Fin n → Flow.Site) :=
  checks epoch typeScope out xs && closed epoch lookupScope &&
    decide (Flow.Safe target src dst sites)

theorem preserved {n epoch ts ls out xs target src dst} {sites : Fin n → Flow.Site}
    (h : edit epoch ts ls out xs target src dst sites = true) (trace : List (Fin n)) :
    checks epoch ts out xs = true ∧ closed epoch ls = true ∧
    trace.map (fun i => Flow.old (sites i)) = trace.map (fun i => Flow.new dst (sites i)) := by
  simp only [edit,Bool.and_eq_true,decide_eq_true_eq] at h
  exact ⟨h.1.1,h.1.2,Flow.unchanged h.2 trace⟩

#print axioms saved
#print axioms origins
#print axioms routeResult
#print axioms preserved
end AppRBS
