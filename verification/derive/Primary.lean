import Lean.Data.Json

namespace Primary
structure Field where
  name : String
  ty : String
  deriving Lean.FromJson

structure Facts where
  key : String
  sourceKey : Option String
  fields : List Field
  deriving Lean.FromJson

def resolve (f : Facts) : Option String :=
  if f.key.isEmpty || f.sourceKey.any (· != f.key) then none else
  match f.fields.filter (fun a => a.name == f.key) with
  | [a] => if a.ty.isEmpty then none else some (a.ty ++ "?")
  | _ => none

theorem selected {f r} (ok : resolve f = some r) :
    ∃ a ∈ f.fields, a.name = f.key ∧ r = a.ty ++ "?" ∧
      ∀ b ∈ f.fields, b.name = f.key → b = a := by
  unfold resolve at ok
  split at ok
  · contradiction
  split at ok
  · rename_i a h
    split at ok
    · contradiction
    have one : a ∈ f.fields.filter (fun b => b.name == f.key) := by simp [h]
    have ha := List.mem_filter.mp one
    refine ⟨a,ha.1,beq_iff_eq.mp ha.2,(Option.some.inj ok).symm,?_⟩
    intro b hb eq
    have mem : b ∈ f.fields.filter (fun c => c.name == f.key) :=
      List.mem_filter.mpr ⟨hb,beq_iff_eq.mpr eq⟩
    simpa [h] using mem
  · contradiction

theorem mismatch {f : Facts} {s} (src : f.sourceKey = some s) (diff : s ≠ f.key) :
    resolve f = none := by simp [resolve,src,diff]

-- A normal read is either nil or a value admitted by the selected
-- attribute's codec. The Rails dispatch premise is supplied by the caller.
variable {V : Type}
def optional (holds : String → V → Prop) (r : String) (v : Option V) :=
  ∃ t, r = t ++ "?" ∧ ∀ x, v = some x → holds t x

theorem normalBound {f : Facts} {r} (ok : resolve f = some r)
    (holds : String → V → Prop) (v : Option V)
    (dispatch : ∀ a ∈ f.fields, a.name = f.key → ∀ x, v = some x → holds a.ty x) :
    optional holds r v := by
  obtain ⟨a,mem,key,shape,_⟩ := selected ok
  exact ⟨a.ty,shape,dispatch a mem key⟩

#print axioms normalBound
#print axioms selected
#print axioms mismatch
end Primary
open Lean Primary
def main (args : List String) : IO Unit := do
  let [file] := args | throw (IO.userError "facts")
  let rows ← IO.ofExcept (fromJson? (α := List Facts) (← IO.ofExcept (Json.parse (← IO.FS.readFile file))))
  IO.println (toJson (rows.map resolve)).compress
