import Lean.Data.Json
open Lean
namespace AliasGraph

structure Node where
  name : String
  body : String
  edges : List String
  deriving FromJson, DecidableEq

structure Graph where
  site : String
  key : String
  roots : List String
  nodes : List Node
  deriving FromJson, DecidableEq

def names (g : Graph) := g.nodes.map Node.name

def closed (g : Graph) :=
  decide (names g).Nodup && g.roots.all (names g).contains &&
    g.nodes.all fun n => n.edges.all (names g).contains

def check (a b : Graph) := decide (a = b) && closed a

-- Finite paths may revisit a recursive alias any number of times.
inductive Reach (g : Graph) : String → Prop
  | root : x ∈ g.roots → Reach g x
  | step : Reach g n.name → n ∈ g.nodes → x ∈ n.edges → Reach g x

theorem present (ok : closed g = true) (h : Reach g x) : x ∈ names g := by
  simp only [closed,Bool.and_eq_true,List.all_eq_true,List.contains_iff_mem] at ok
  cases h with
  | root m => exact ok.1.2 _ m
  | step _ n m => exact ok.2 _ n _ m

theorem preserved (ok : check a b = true) (h : Reach a x) :
    Reach b x ∧ ∃ n ∈ a.nodes, n.name = x ∧ n ∈ b.nodes := by
  simp only [check,Bool.and_eq_true,decide_eq_true_eq] at ok
  obtain ⟨n,m,eq⟩ := List.mem_map.mp (present ok.2 h)
  rw [← ok.1]
  exact ⟨h,n,m,eq,m⟩

def retain (g : Graph) (cut : List String) :=
  !(names g).any cut.contains

theorem revoked (ok : check a b = true) (h : Reach a x) (lost : x ∈ cut) :
    retain b cut = false := by
  obtain ⟨_,n,_,eq,m⟩ := preserved ok h
  simp only [retain,Bool.not_eq_false',List.any_eq_true,List.contains_iff_mem]
  exact ⟨x,List.mem_map.mpr ⟨n,m,eq⟩,lost⟩
#print axioms preserved
#print axioms revoked
end AliasGraph

def main (args : List String) : IO Unit := do
  let .ok pairs := Json.parse (← IO.FS.readFile args.head!) >>=
    fromJson? (α := List (AliasGraph.Graph × AliasGraph.Graph))
    | throw (IO.userError "bad graphs")
  IO.println (toJson (pairs.map fun (a,b) => AliasGraph.check a b)).compress
