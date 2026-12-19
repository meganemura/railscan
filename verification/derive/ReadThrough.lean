import Lean.Data.Json
namespace ReadThrough
structure Contract where
  lookupTypes : List String
  blockTypes : List String
  writable : List String
  result : List String
  deriving Lean.FromJson

-- The hit path excludes nil. This API has no false-valued reads.
inductive Exit (c : Contract) : Option String → String → Prop where
  | hit : t ∈ c.lookupTypes → t ≠ "nil" → Exit c none t
  | miss : "nil" ∈ c.lookupTypes → t ∈ c.blockTypes → Exit c (some t) t

def check (c : Contract) :=
  c.lookupTypes.all (fun t => t == "nil" || c.result.contains t) &&
  c.blockTypes.all (fun t => c.writable.contains t && c.result.contains t)

theorem sound (ok : check c = true) (r : Exit c w t) :
    t ∈ c.result ∧ ∀ x, w = some x → x ∈ c.writable ∧ t = x := by
  simp [check] at ok
  cases r with
  | hit mem ne => exact ⟨(ok.1 _ mem).resolve_left ne, by simp⟩
  | miss _ mem =>
    obtain ⟨write,ret⟩ := ok.2 _ mem
    exact ⟨ret,by simp [write]⟩

theorem necessary (miss : "nil" ∈ c.lookupTypes)
    (h : ∀ w t, Exit c w t → t ∈ c.result ∧ ∀ x, w = some x → x ∈ c.writable) :
    check c = true := by
  simp [check]
  constructor
  · intro t mem
    by_cases eq : t = "nil"
    · exact .inl eq
    · exact .inr (h _ _ (.hit mem eq)).1
  · intro t mem
    have p := h _ _ (.miss miss mem)
    exact ⟨p.2 t rfl,p.1⟩
end ReadThrough
#print axioms ReadThrough.sound
#print axioms ReadThrough.necessary
open Lean ReadThrough
def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let .ok ds := Json.parse data >>= fromJson? (α := List Contract)
    | throw (IO.userError "invalid certificate")
  IO.println (toJson (ds.map check)).compress
