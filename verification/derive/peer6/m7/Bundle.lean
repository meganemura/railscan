import Lean
namespace Bundle
structure Member where
  owner : String
  name : String
  signatures : List String
  deriving Lean.FromJson, DecidableEq
def key (r : Member) := (r.owner,r.name)
def valid (parts : List (List Member)) (out : List Member) :=
  decide (parts.flatten = out) && decide (out.map key).Nodup

theorem unique (ok : valid parts out = true) (p : r ∈ out) (q : u ∈ out) (eq : key r = key u) :
    r = u := by
  have nd := of_decide_eq_true (Bool.and_eq_true_iff.mp ok).2
  clear ok
  induction out with
  | nil => contradiction
  | cons v vs ih =>
    rw [List.map_cons,List.nodup_cons] at nd
    rcases List.mem_cons.mp p with rfl|inR <;> rcases List.mem_cons.mp q with rfl|inU
    · rfl
    · exact False.elim (nd.1 (eq.symm ▸ List.mem_map_of_mem (f := key) inU))
    · exact False.elim (nd.1 (eq ▸ List.mem_map_of_mem (f := key) inR))
    · exact ih inR inU nd.2

theorem preserves (ok : valid parts out = true) :
    (∀ r, r ∈ out ↔ ∃ part ∈ parts, r ∈ part) := by
  have eq := of_decide_eq_true (Bool.and_eq_true_iff.mp ok).1
  intro r
  rw [← eq,List.mem_flatten]

def Contract (safe : Member → Prop) (part : List Member) := ∀ r ∈ part, safe r
theorem compose (ok : valid parts out = true)
    (each : ∀ part ∈ parts, Contract safe part) : Contract safe out := by
  intro r m
  obtain ⟨p,hp,hr⟩ := (preserves ok r).mp m
  exact each p hp r hr
#print axioms compose
#print axioms unique
end Bundle

open Bundle
structure Input where
  parts : List (List Member)
  output : List Member
  deriving Lean.FromJson

def main (args : List String) : IO Unit := do
  let a ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := Input))
  unless a.parts.map List.length == [30,22,5] && valid a.parts a.output do throw (IO.userError "merge")
  for m in a.output do
    let changed := a.output.map fun u => if u = m then {u with signatures := []} else u
    if valid a.parts changed || valid a.parts (a.output.erase m) ||
        valid ([m] :: a.parts) (m :: a.output) then throw (IO.userError "control")
