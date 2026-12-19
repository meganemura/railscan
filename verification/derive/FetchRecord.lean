import Lean.Data.Json
namespace FetchRecord
structure Bound where
  url : List String
  title : List String
deriving Lean.FromJson, Lean.ToJson
inductive Reach (b : Bound) : String → String → Prop where
  | init : u ∈ b.url → Reach b u "::String"
  | url : Reach b u t → v ∈ b.url → Reach b v t
  | title : Reach b u t → v ∈ b.title → Reach b u v

-- A rescue can observe any prefix, even immediately after a destructive update.
def check (b d : Bound) : Bool :=
  d.title.contains "::String" && b.url.all d.url.contains && b.title.all d.title.contains

theorem sound (ok : check b d = true) (h : Reach b u t) :
    u ∈ d.url ∧ t ∈ d.title := by
  simp [check] at ok
  induction h with
  | init m => exact ⟨ok.1.2 _ m, ok.1.1⟩
  | url _ m ih => exact ⟨ok.1.2 _ m, ih.2⟩
  | title _ m ih => exact ⟨ih.1, ok.2 _ m⟩

theorem necessary (seed : u ∈ b.url)
    (ok : ∀ x y, Reach b x y → x ∈ d.url ∧ y ∈ d.title) :
    check b d = true := by
  simp [check]
  exact ⟨⟨(ok _ _ (.init seed)).2, fun _ m => (ok _ _ (.init m)).1⟩,
    fun _ m => (ok _ _ (.title (.init seed) m)).2⟩
end FetchRecord
#print axioms FetchRecord.sound
#print axioms FetchRecord.necessary
open Lean FetchRecord
def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let .ok pairs := Json.parse data >>= fromJson? (α := List (Bound × Bound))
    | throw (IO.userError "invalid certificate")
  IO.println (toJson (pairs.map fun (w,d) => check w d)).compress
