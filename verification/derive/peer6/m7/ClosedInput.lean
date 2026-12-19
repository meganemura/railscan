import ConstructorInputCore
namespace ClosedInput
open ConstructorInput

structure Argument where
  key : String
  atom : String
  deriving Lean.FromJson

structure Packet where
  evidence : Evidence
  args : List Argument
  deriving Lean.FromJson

-- These disjunctions are supplied only for the restricted grammar
-- of atomic type names and literal enums without embedded separators.
def accepts (p : Packet) :=
  check p.evidence && decide (p.args.map Argument.key).Nodup &&
    p.args.all fun a => p.evidence.decoded.any fun f =>
      f.key == a.key && (f.ty.splitOn " | ").contains a.atom

def has (v ty : String) := v ∈ ty.splitOn " | "

theorem within {p : Packet} (ok : accepts p = true) :
    Within has p.evidence.decoded (p.args.map fun a => (a.key,a.atom)) := by
  simp only [accepts,Bool.and_eq_true,List.all_eq_true,List.any_eq_true,
    beq_iff_eq,List.contains_iff_mem] at ok
  intro k v hv
  obtain ⟨a,member,eq⟩ := List.mem_map.mp hv
  cases eq
  obtain ⟨⟨name,ty⟩,inside,eq,atom⟩ := ok.2 a member
  change name = a.key at eq
  subst name
  exact ⟨ty,inside,atom⟩

theorem excludes {p : Packet} (ok : accepts p = true) (a : Argument)
    (h : a ∈ p.args) : a.key ∉ p.evidence.protectedKeys := by
  have valid := ok
  simp only [accepts,Bool.and_eq_true] at valid
  exact untouched valid.1.1 (within ok) (v:=a.atom) (List.mem_map.mpr ⟨a,h,rfl⟩)

#print axioms within
theorem values {p : Packet} (ok : accepts p = true)
    (meaning : V → String → Prop) (xs : List (String × V))
    (bound : ∀ k v, (k,v) ∈ xs → ∃ a ∈ p.args, a.key = k ∧ meaning v a.atom)
    (union : ∀ v a t, meaning v a → has a t → meaning v t) :
    Within meaning p.evidence.decoded xs := by
  intro k v h
  obtain ⟨a,m,eq,ty⟩ := bound k v h
  subst k
  obtain ⟨t,field,atom⟩ := within ok a.key a.atom (List.mem_map.mpr ⟨a,m,rfl⟩)
  exact ⟨t,field,union _ _ _ ty atom⟩
#print axioms values
#print axioms excludes
end ClosedInput
open Lean
def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List ClosedInput.Packet)
    | throw (IO.userError "bad packet")
  IO.println (toJson (rows.map ClosedInput.accepts)).compress
