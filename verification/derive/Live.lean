import Bundle

namespace Live
structure Lookup where
  owner : String
  key : String
  reader : String
  codec : String
  deriving Lean.FromJson, DecidableEq

structure Evidence where
  base : Bundle.Certificate
  required : List Lookup
  observed : List Lookup
  finalReaders : List (String × String)
  mirrors : List (String × String)
  deriving Lean.FromJson

def keep (live : List Lookup) (q : Lookup) : Bool :=
  decide (live.filter (fun x => x.owner == q.owner) = [q])

def applyOne (live : List Lookup) (q : Lookup) (r : String) :=
  if keep live q then r else "untyped"

theorem retained {live q r} (h : applyOne live q r ≠ "untyped") :
    q ∈ live ∧ ∀ b ∈ live, b.owner = q.owner → b = q := by
  unfold applyOne at h
  split at h
  · rename_i ok
    have he := of_decide_eq_true ok
    have mem : q ∈ live.filter (fun x => x.owner == q.owner) := by simp [he]
    refine ⟨(List.mem_filter.mp mem).1,?_⟩
    intro b hb eq
    have hit : b ∈ live.filter (fun x => x.owner == q.owner) :=
      List.mem_filter.mpr ⟨hb,beq_iff_eq.mpr eq⟩
    simpa [he] using hit
  · contradiction

theorem independent {live q r} (extra : Lookup) (other : extra.owner ≠ q.owner) :
    applyOne (extra :: live) q r = applyOne live q r := by
  simp [applyOne,keep,other]

def check (c : Evidence) : Bool :=
  Bundle.check c.base &&
  decide (c.mirrors = c.finalReaders) &&
  decide (c.required.map Lookup.owner = c.base.owners) &&
  decide (c.required.map Lookup.key = c.base.models.map (fun m => m.facts.key)) &&
  c.required.all (fun q => q.reader == "ActiveRecord::AttributeMethods::PrimaryKey" && !q.codec.isEmpty) &&
  decide (c.finalReaders = (c.required.zip c.base.readers).map fun (q,item) =>
    (q.owner,applyOne c.observed q item.2))

theorem mirrorsAgree {c} (ok : check c = true) : c.mirrors = c.finalReaders := by
  simp only [check,Bool.and_eq_true,decide_eq_true_eq] at ok
  exact ok.1.1.1.1.2

#print axioms mirrorsAgree
#print axioms retained
#print axioms independent
end Live
open Lean
def main (args : List String) : IO Unit := do
  let [file] := args | throw (IO.userError "evidence")
  let rows ← IO.ofExcept (fromJson? (α := List Live.Evidence) (← IO.ofExcept (Json.parse (← IO.FS.readFile file))))
  IO.println (toJson (rows.map Live.check)).compress
