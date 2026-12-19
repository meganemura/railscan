import Lean
namespace OwnerClosure
structure Node where
  key : String
  deps : List String
  live : Bool
  keep : Bool
  rank : Nat
  deriving Lean.FromJson

def check (ns : List Node) (n : Node) :=
  if n.keep then
    n.live && n.deps.all fun k => ns.any fun m => m.key == k && m.keep
  else
    !n.live || ns.any fun m => n.deps.contains m.key && !m.keep && decide (m.rank < n.rank)

def valid (ns : List Node) :=
  decide (ns.map Node.key).Nodup && ns.all (check ns)

def Closed (ns : List Node) (p : String → Prop) :=
  ∀ n ∈ ns, p n.key → n.live = true ∧ ∀ k ∈ n.deps, ∃ m ∈ ns, m.key = k ∧ p m.key

def kept (ns : List Node) (key : String) :=
  ∃ n ∈ ns, n.key = key ∧ n.keep = true

theorem identical (ok : valid ns = true) (p : a ∈ ns) (q : b ∈ ns)
    (eq : a.key = b.key) : a = b := by
  have nd := of_decide_eq_true (Bool.and_eq_true_iff.mp ok).1
  clear ok
  induction ns with
  | nil => contradiction
  | cons v vs ih =>
    rw [List.map_cons,List.nodup_cons] at nd
    rcases List.mem_cons.mp p with rfl|inR <;> rcases List.mem_cons.mp q with rfl|inU
    · rfl
    · exact False.elim (nd.1 (eq.symm ▸ List.mem_map_of_mem (f := Node.key) inU))
    · exact False.elim (nd.1 (eq ▸ List.mem_map_of_mem (f := Node.key) inR))
    · exact ih inR inU nd.2

theorem sound (ok : valid ns = true) : Closed ns (kept ns) := by
  rintro n mem ⟨m,hm,e,h⟩
  obtain rfl := identical ok hm mem e
  have c := List.all_eq_true.mp (Bool.and_eq_true_iff.mp ok).2 m hm
  simp [check,h] at c
  refine ⟨c.1,?_⟩
  intro k hk
  obtain ⟨d,hd,ed,yes⟩ := c.2 k hk
  exact ⟨d,hd,ed,d,hd,rfl,yes⟩

theorem maximal (ok : valid ns = true) (closed : Closed ns p)
    (n : Node) (mem : n ∈ ns) (yes : p n.key) : n.keep = true := by
  obtain ⟨live,children⟩ := closed n mem yes
  have c := List.all_eq_true.mp (Bool.and_eq_true_iff.mp ok).2 n mem
  cases h : n.keep with
  | true => rfl
  | false =>
    simp [check,h,live] at c
    obtain ⟨m,hm,⟨edge,no⟩,lt⟩ := c
    obtain ⟨d,hd,eq,child⟩ := children _ edge
    rw [eq] at child
    have mh := maximal ok closed m hm child
    simp [no] at mh
termination_by n.rank
#print axioms sound
#print axioms maximal
end OwnerClosure

open OwnerClosure
def main (args : List String) : IO Unit := do
  let graphs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List (List Node)))
  for ns in graphs do
    unless valid ns do throw (IO.userError "certificate")
    for n in ns do
      let bad := ns.map fun m => if m.key == n.key then {m with keep := !m.keep} else m
      if valid bad || valid (n :: ns) then throw (IO.userError "tampered")
