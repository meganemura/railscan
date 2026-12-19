import Graphs
namespace Pages

def paginate (n : Nat) (xs : List α) := (xs.take n, decide (xs.length > n))

theorem bounded {P : α → Prop} {xs : List α} (typed : ∀ x ∈ xs, P x) (n : Nat) :
    (∀ x ∈ (paginate n xs).1, P x) ∧ ((paginate n xs).2 = true ↔ n < xs.length) := by
  exact ⟨fun x h => typed x (List.mem_of_mem_take h),by simp [paginate]⟩

inductive Route where
  | bypass | miss | retry | hit
  deriving DecidableEq

def result (r : Route) (fresh stored : α) := if r == .hit then stored else fresh

theorem safe {P : α → Prop} {fresh stored : α} (block : P fresh)
    (r : Route) (old : r = .hit → P stored) : P (result r fresh stored) := by
  cases r <;> simp_all [result]

example : result .hit [1] [2] ≠ result .miss [1] [2] := by decide

structure Plan where
  model : String
  arg : String
  ret : String
  opts : String
  blockSlot : String
  cached : String
  inventory : List String
  cachedEntries : List String
  entries : List String
  blocks : List String
  deriving Lean.FromJson

def tuple (p : Plan) := "[ ::Array[::" ++ p.model ++ "], bool ]"
def options (p : Plan) :=
  if p.model == "Story" then "::Hash[::Symbol, bool | ::String | ::User]"
  else "::Hash[::Symbol, bool | ::String | { param: ::String, dur: ::Integer, intv: ::String, human: ::String, placeholder: false }]"
def blockSig (p : Plan) :=
  "{ (?::String, ?::ActiveSupport::Cache::WriteOptions) -> " ++ tuple p ++ " }"

def pageOK (p : Plan) (a : List String) :=
  (p.model == "Story" || p.model == "Topic") && !p.entries.isEmpty &&
  decide p.entries.Nodup && p.entries == p.inventory && ["closed","scope","array"].all a.contains

def infer (p : Plan) (a : List String) : List (String × String) :=
  if pageOK p a then
    [(p.arg,"::_" ++ p.model ++ "PageScope"),(p.ret,tuple p)] ++
    (if p.blocks == p.cachedEntries && !p.blocks.isEmpty && decide p.blocks.Nodup && p.blocks.all p.entries.contains &&
        ["options","forward","hit"].all a.contains then
      [(p.opts,options p),(p.blockSlot,blockSig p),(p.cached,tuple p)] else [])
  else []

theorem hitRequired {p a} (unique : p.cached ≠ p.arg ∧ p.cached ≠ p.ret)
    (h : (p.cached,tuple p) ∈ infer p a) : "hit" ∈ a := by
  apply Classical.byContradiction
  intro bad
  simp [infer,bad,unique.1,unique.2] at h

structure Bundle where
  plans : List Plan
  arms : List Keys.Arm
  deriving Lean.FromJson

def check (prior : Keys.Arm) (ps : List Plan) (arm : Keys.Arm) :=
  let ids := ps.flatMap fun p => [p.arg,p.ret,p.opts,p.blockSlot,p.cached]
  let add := ps.flatMap fun p => infer p arm.available
  decide ids.Nodup && ids.all (fun id => prior.actual.contains (id,none)) &&
    decide (prior.actual.map (fun (id,t) => (id,t.or (add.lookup id))) = arm.actual)

#print axioms bounded
#print axioms safe
#print axioms hitRequired
end Pages
open Lean
def Pages.replay (args : List String) : IO (Keys.Arm × List Bool) := do
  let file::chain := args | throw (IO.userError "pages graphs actions pairs keys")
  let b ← IO.ofExcept (fromJson? (α := Pages.Bundle) (← IO.ofExcept (Json.parse (← IO.FS.readFile file))))
  let (g,checks) ← Graphs.replay chain
  unless checks == List.replicate 7 true ++ List.replicate 6 false ++ [true,false,true] do
    throw (IO.userError "prior replay mismatch")
  let some prior := g.arms.head? | throw (IO.userError "prior")
  let some top := b.arms.head? | throw (IO.userError "no pages")
  let missing := b.plans.map fun p => {p with entries := p.entries.drop 1}
  let stale := b.plans.map fun p => {p with blocks := p.blocks.drop 1}
  return (top,b.arms.map (Pages.check prior b.plans) ++
    [Pages.check prior missing top, Pages.check prior stale top])

def main (args : List String) : IO Unit := do
  let (_,checks) ← Pages.replay args
  IO.println (toJson checks).compress
