import Lean.Data.Json
namespace ContentFlow

inductive Value where
  | absent
  | safe (bytes : String)
  | other

def Typed : Value → Prop
  | .other => False
  | _ => True

abbrev Flow := String → Value
def Valid (s : Flow) := ∀ k, Typed (s k)

-- Presence may clear a blank buffer. Successful capture may be empty.
inductive Step (k : String) (s : Flow) : Flow → Value → Prop where
  | get : Step k s s (s k)
  | blank : Step k s s .absent
  | emptyCapture : Step k s s .absent
  | append (bytes : String) :
      Step k s (fun j => if j = k then .safe bytes else s j) .absent

theorem preserves (h : Valid s) (r : Step k s t v) : Valid t ∧ Typed v := by
  cases r with
  | get => exact ⟨h,h k⟩
  | blank | emptyCapture => exact ⟨h,True.intro⟩
  | append bytes =>
    refine ⟨?_,True.intro⟩
    intro j
    dsimp only
    split
    · trivial
    · exact h j

inductive Run : Flow → List String → Flow → List Value → Prop where
  | done : Run s [] s []
  | more : Step k s t v → Run t ks u vs → Run s (k::ks) u (v::vs)

theorem sound (r : Run s ks t vs) (h : Valid s) :
    Valid t ∧ ∀ v ∈ vs, Typed v := by
  induction r with
  | done => exact ⟨h,by simp⟩
  | more step _ ih =>
    obtain ⟨next,typed⟩ := preserves h step
    obtain ⟨final,tail⟩ := ih next
    refine ⟨final,?_⟩
    intro v hv
    rcases List.mem_cons.mp hv with rfl|e
    · exact typed
    · exact tail v e

def covers (keys sites : List String) := sites.all (fun k => keys.contains k)
theorem included (ok : covers keys sites = true) (atSite : k ∈ sites) : k ∈ keys :=
  List.contains_iff_mem.mp (List.all_eq_true.mp ok k atSite)

#print axioms sound
#print axioms included
end ContentFlow

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let (keys,sites) ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List String × List String))
  IO.println (Lean.toJson (((keys :: keys.map (fun k => keys.erase k))).map (fun ks => ContentFlow.covers ks sites))).compress
