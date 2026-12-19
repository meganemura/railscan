import BoundedWriter
namespace WriterFrame
open BoundedWriter
variable {V : Type} {D : String → V → Prop}

def unused (rs : List Sig) (k : Key) := k ∉ rs.map field

theorem frame (prior : safe D rs s) (fresh : unused rs k)
    (X : V → Prop) (arg : X v) : X v ∧ safe D rs (put s k v) := by
  refine ⟨arg,?_⟩
  intro r mr
  have diff : field r ≠ k := by
    intro eq
    exact fresh (List.mem_map.mpr ⟨r,mr,eq⟩)
  simpa [put,diff] using prior r mr

def cache (truth : V → Bool) (x count : V) : V :=
  if truth x then x else count

theorem maximal (truth : V → Bool) (I X : V → Prop) (count : V) (hi : I count) :
    (∀ v, X v → I (cache truth v count)) ↔
    (∀ v, X v → (truth v = false ∨ I v)) := by
  constructor
  · intro h v arg
    cases eq : truth v with
    | false => exact .inl rfl
    | true => exact .inr (by simpa [cache,eq] using h v arg)
  · intro h v arg
    rcases h v arg with no | yes
    · simpa [cache,no] using hi
    · unfold cache
      split <;> assumption

theorem cacheCall (truth : V → Bool) (I X : V → Prop)
    (bound : ∀ v, X v → truth v = false ∨ I v)
    (arg : X v) (hi : I count) :
    X v ∧ I (cache truth v count) :=
  ⟨arg, (maximal truth I X count hi).mpr bound v arg⟩

structure Audit where
  readers : List Sig
  free : List Sig
  deriving Lean.FromJson
#print axioms frame
#print axioms maximal
#print axioms cacheCall
end WriterFrame

open WriterFrame BoundedWriter
def main (args : List String) : IO Unit := do
  let f ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := Audit))
  unless f.readers.length == 18 && f.free.length == 3 && decide (f.free.map field).Nodup &&
    f.free.all (fun r => r.ty == "[X] (X) -> X" && !(f.readers.map field).contains (field r))
    do throw (IO.userError "frame")
