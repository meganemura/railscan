import AccessorCore
open Body Accessor Correlated
namespace AccessorContract
structure Contract where
  pair : Pair
  input : String
  output : String
  readType : String
  deriving Lean.FromJson

def encode (b : Bool) := if b then "::String?" else "::String"
def accepts (t : String) (v : V) := ∃ b, t = encode b ∧ Allowed b v

def check (c : Contract) :=
  !c.pair.sources.isEmpty && decide (c.input = encode (bound c.pair.sources)) &&
    decide (c.output = c.input) && decide (c.readType = encode true)

theorem sound {c : Contract} (valid : check c = true)
    (api : Bridge world c.pair l initial snapshot getter setter)
    (input : accepts c.input v)
    (put : world.send setter (.obj l.objectId) [v] before = some (.ok result,after))
    (get : world.send getter (.obj l.objectId) [] later = some (.ok value,last)) :
    accepts c.output result ∧ snapshot after l = v ∧ accepts c.readType value := by
  simp only [check,Bool.and_eq_true,decide_eq_true_eq] at valid
  obtain ⟨⟨⟨_,i⟩,o⟩,r⟩ := valid
  obtain ⟨b,eq,h⟩ := input
  have injective : ∀ a b, encode a = encode b → a = b := by decide
  have hb := injective _ _ (eq.symm.trans i)
  rw [hb] at h
  obtain ⟨res,stored⟩ := setterResult api h put
  exact ⟨⟨_,o.trans i,res⟩,stored,⟨_,r,reader api get⟩⟩
#print axioms sound
end AccessorContract

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cs ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List AccessorContract.Contract))
  IO.println (Lean.toJson (cs.map AccessorContract.check)).compress
