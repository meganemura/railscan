import Lean.Data.Json
set_option synthInstance.maxSize 4096
namespace FetchFlow
inductive Response where
  | success | absent | other
inductive Fetch : Response → Prop where
  | ok : Fetch .success
  | timeout : Fetch .absent
  | tooLarge : Fetch .absent
  | unmatched : Fetch .absent
  | redirect : Fetch r → Fetch r
  | rescued : Fetch .absent

theorem fetch_bound (h : Fetch r) : r = .success ∨ r = .absent := by
  induction h <;> simp_all

-- Calls may occur after a nil guard. A normal result can traverse an
-- arbitrary number of forwarding edges, even through recursive calls.
structure Edge where
  src : Nat
  dst : Nat
  guarded : Bool
deriving Lean.FromJson, DecidableEq
structure Row where
  slot : Nat
  types : List String
deriving Lean.FromJson, DecidableEq
structure Graph where
  rows : List Row
  edges : List Edge
deriving Lean.FromJson, DecidableEq

def has (g : Graph) (i : Nat) (t : String) :=
  ∃ r ∈ g.rows, r.slot = i ∧ t ∈ r.types

abbrev accepts (g : Graph) :=
  (g.rows.map Row.slot).Nodup ∧
  (∀ r ∈ g.rows, r.types ≠ []) ∧
  ∀ e ∈ g.edges, (∃ d ∈ g.rows, d.slot = e.dst) ∧
    (∃ r ∈ g.rows, r.slot = e.src) ∧
    ∀ r ∈ g.rows, r.slot = e.src →
      ∀ t ∈ r.types, (e.guarded = false ∨ t ≠ "nil") →
        ∃ q ∈ g.rows, q.slot = e.dst ∧ t ∈ q.types

inductive Flow (g : Graph) (seed : Nat → String → Prop) : Nat → String → Prop where
  | initial : seed i t → Flow g seed i t
  | step (e : Edge) : e ∈ g.edges → Flow g seed e.src t →
      (e.guarded = false ∨ t ≠ "nil") → Flow g seed e.dst t

theorem sound (h : accepts g) (roots : ∀ i t, seed i t → has g i t)
    (run : Flow g seed i t) : has g i t := by
  induction run with
  | initial p => exact roots _ _ p
  | step e mem _ ok ih =>
    obtain ⟨q,hq,src,ty⟩ := ih
    exact (h.2.2 e mem).2.2 q hq src _ ty ok
-- Separate reference topology for the pinned three jobs, not a proof
-- of the Ruby extractor. Removing an edge must not ease the obligation.
def required : List Edge :=
  [⟨382,383,true⟩, ⟨384,387,false⟩, ⟨388,381,false⟩,
   ⟨392,393,false⟩, ⟨394,389,false⟩, ⟨429,432,true⟩,
   ⟨431,432,true⟩, ⟨434,437,false⟩, ⟨438,440,false⟩]

theorem checked (h : accepts g) (topology : g.edges = required)
    (roots : ∀ i t, seed i t → has g i t)
    (run : Flow {g with edges := required} seed i t) : has g i t := by
  rw [← topology] at run
  exact sound h roots run
end FetchFlow
#print axioms FetchFlow.checked
#print axioms FetchFlow.sound
#print axioms FetchFlow.fetch_bound
open FetchFlow
def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let .ok g := Lean.Json.parse data >>= Lean.fromJson? (α := Graph)
    | throw (IO.userError "bad graph")
  letI : Decidable (accepts g) := by unfold accepts; infer_instance
  if accepts g ∧ g.edges = required then IO.println "accepted" else throw (IO.userError "bad flow")
