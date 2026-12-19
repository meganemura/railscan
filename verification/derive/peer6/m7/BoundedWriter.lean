import Lean
namespace BoundedWriter

structure Sig where
  owner : String
  name : String
  ty : String
  deriving Lean.FromJson, DecidableEq
structure File where
  rows : List Sig
  writes : List Sig
  deriving Lean.FromJson

def paired (r : Sig) : Sig := {r with name := r.name ++ "="}

def accepted (rs ws : List Sig) := decide (rs.map paired = ws)

theorem origin (ok : accepted rs ws = true) (mem : w ∈ ws) :
    ∃ r ∈ rs, paired r = w := by
  rw [← of_decide_eq_true ok] at mem
  exact List.mem_map.mp mem

abbrev Key := String × String
def field (r : Sig) : Key := (r.owner,r.name)

variable {V : Type}
def safe (D : String → V → Prop) (rs : List Sig) (s : Key → V) :=
  ∀ r ∈ rs, D r.ty (s (field r))

def put (s : Key → V) (k : Key) (v : V) : Key → V :=
  fun j => if j = k then v else s j

inductive Call (D : String → V → Prop) (rs ws : List Sig)
    (s : Key → V) (X : V → Prop) : (Key → V) → V → Prop where
  | normal {r : Sig} {v : V} : r ∈ rs → paired r ∈ ws →
      (∀ x, X x → D (paired r).ty x) → X v →
      Call D rs ws s X (put s (field r) v) v

theorem unique {out : List Sig} (p : r ∈ out) (q : u ∈ out) (eq : field r = field u)
    (nd : (out.map field).Nodup) : r = u := by
  induction out with
  | nil => contradiction
  | cons v vs ih =>
    rw [List.map_cons,List.nodup_cons] at nd
    rcases List.mem_cons.mp p with rfl|inR <;> rcases List.mem_cons.mp q with rfl|inU
    · rfl
    · exact False.elim (nd.1 (eq.symm ▸ List.mem_map_of_mem (f := field) inU))
    · exact False.elim (nd.1 (eq ▸ List.mem_map_of_mem (f := field) inR))
    · exact ih inR inU nd.2

theorem preserves (prior : safe D rs s) (keys : (rs.map field).Nodup)
    (call : Call D rs ws s X after ret) : X ret ∧ safe D rs after := by
  cases call with
  | @normal r v mr _ bound arg =>
    refine ⟨arg,?_⟩
    intro u mu
    unfold put
    split
    · rename_i eq
      have same := unique mu mr eq keys
      subst u
      exact bound _ arg
    · exact prior u mu

theorem necessary {X : V → Prop} {D : String → V → Prop} (r : Sig) (mr : r ∈ rs)
    (h : ∀ v, X v → safe D rs (put s (field r) v)) :
    ∀ v, X v → D r.ty v := by
  intro v hv
  simpa [put] using h v hv r mr

#print axioms preserves
#print axioms necessary
end BoundedWriter

open BoundedWriter
def main (args : List String) : IO Unit := do
  let f ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := File))
  unless f.rows.length == 18 && decide (f.rows.map field).Nodup && accepted f.rows f.writes do
    throw (IO.userError "pairing")
  for w in f.writes do
    let changed := f.writes.map fun u => if u = w then {u with ty := "untyped"} else u
    if accepted f.rows changed || accepted f.rows (f.writes.erase w) then throw (IO.userError "control")
