import Lean.Data.Json
namespace FormatExit
inductive Leaf where
| literal | render | redirect | implicit | truth | falsity | head | integer
deriving Lean.FromJson, DecidableEq

-- External API contracts on normal completion, including registered handlers.
def label : Leaf → String
| .literal | .render => "::String"
| .redirect | .integer => "::Integer"
| .implicit => "nil"
| .head | .truth => "true"
| .falsity => "false"

structure Plan where
  early : List Leaf
  handlers : List (List Leaf)
deriving Lean.FromJson

inductive Returns (p : Plan) : Leaf → Prop
| early {x} : x ∈ p.early → Returns p x
| selected {h x} : h ∈ p.handlers → x ∈ h → Returns p x

def types (p : Plan) :=
  ((p.early ++ p.handlers.flatten).map label).eraseDups

theorem range (p : Plan) (s : String) :
    s ∈ types p ↔ ∃ x, Returns p x ∧ label x = s := by
  simp only [types,List.mem_eraseDups,List.mem_map,List.mem_append,List.mem_flatten]
  constructor
  · rintro ⟨x,h,eq⟩
    refine ⟨x,?_,eq⟩
    rcases h with he | ⟨_,hh,hx⟩
    · exact .early he
    · exact .selected hh hx
  · rintro ⟨x,h,eq⟩
    refine ⟨x,?_,eq⟩
    cases h with
    | early he => exact .inl he
    | selected hh hx => exact .inr ⟨_,hh,hx⟩

theorem sound {V : Type} {fits : V → String → Prop} {v : V} {p x}
    (path : Returns p x) (contract : fits v (label x)) :
    ∃ s ∈ types p, fits v s :=
  ⟨_, (range p _).mpr ⟨x,path,rfl⟩, contract⟩

example : "::Integer" ∈ types ⟨[.redirect],[[.render]]⟩ := by decide
example : "nil" ∈ types ⟨[],[[.implicit],[.render]]⟩ := by decide
end FormatExit
#print axioms FormatExit.sound

def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let .ok plans := Lean.Json.parse data >>= Lean.fromJson? (α := List FormatExit.Plan)
    | throw (IO.userError "bad exit")
  IO.println (Lean.toJson (plans.map FormatExit.types)).compress
