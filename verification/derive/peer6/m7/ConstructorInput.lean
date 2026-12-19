import ConstructorReturnCore
namespace ConstructorInput
open ConstructorReturn
structure Field where
  key : String
  ty : String
  deriving Lean.FromJson, DecidableEq
structure Evidence where
  contract : Contract
  owner : String
  schema : List Field
  writers : List Field
  protectedKeys : List String
  decoded : List Field
  deriving Lean.FromJson

def check (e : Evidence) :=
  ConstructorReturn.check e.contract && e.contract.domain == [e.owner] &&
    !e.decoded.isEmpty && decide (e.decoded.map Field.key).Nodup &&
    e.decoded.all (fun f => !f.ty.isEmpty && !f.ty.contains "untyped" &&
      e.schema.contains f && e.writers.contains f && !e.protectedKeys.contains f.key)

variable {V S : Type}
def Within (has : V → String → Prop) (fields : List Field) (attrs : List (String × V)) :=
  ∀ k v, (k,v) ∈ attrs → ∃ ty, ⟨k,ty⟩ ∈ fields ∧ has v ty

theorem project {e : Evidence} (h : check e = true) :
    ∀ f ∈ e.decoded, f ∈ e.schema ∧ f ∈ e.writers ∧ f.key ∉ e.protectedKeys := by
  simp only [check,Bool.and_eq_true,List.all_eq_true,List.contains_iff_mem] at h
  intro f m
  have q := h.2 f m
  exact ⟨q.1.1.2,q.1.2,by simpa using q.2⟩

inductive Assign (put : String → V → S → S → Prop) : S → List (String × V) → S → Prop where
  | done : Assign put s [] s
  | write : put k v s t → Assign put t rest z → Assign put s ((k,v)::rest) z

theorem preserve {e : Evidence} (ok : check e = true)
    (has : V → String → Prop) (valid : S → Prop)
    (put : String → V → S → S → Prop)
    (safe : ∀ k ty v s t, ⟨k,ty⟩ ∈ e.schema → ⟨k,ty⟩ ∈ e.writers →
      k ∉ e.protectedKeys → has v ty → valid s → put k v s t → valid t)
    (run : Assign put s attrs t) (input : Within has e.decoded attrs)
    (initial : valid s) : valid t := by
  induction run with
  | done => exact initial
  | @write k v a b rest z step _ ih =>
    obtain ⟨ty,h,m⟩ := input k v (by simp)
    obtain ⟨db,writer,free⟩ := project ok _ h
    exact ih (fun i x hx => input i x (List.mem_cons_of_mem _ hx))
      (safe _ _ _ _ _ db writer free m initial step)

#print axioms preserve
theorem untouched {e : Evidence} (ok : check e = true)
    (input : Within has e.decoded attrs) (member : (k,v) ∈ attrs) :
    k ∉ e.protectedKeys := by
  obtain ⟨_,m,_⟩ := input k v member
  exact (project ok _ m).2.2

-- Disjoint key names alone do not frame custom setters.
theorem frame {e : Evidence} (ok : check e = true)
    (has : V → String → Prop) (read : S → T)
    (put : String → V → S → S → Prop)
    (writes : ∀ k v a b, k ∉ e.protectedKeys → put k v a b → read b = read a)
    (run : Assign put s attrs t) (input : Within has e.decoded attrs) :
    read t = read s := by
  induction run with
  | done => rfl
  | @write k v a b rest z step _ ih =>
    have free := untouched ok input (k:=k) (v:=v) (by simp)
    exact (ih (fun i x hx => input i x (List.mem_cons_of_mem _ hx))).trans (writes k v a b free step)
#print axioms frame
end ConstructorInput
open Lean
def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List ConstructorInput.Evidence)
    | throw (IO.userError "bad input")
  IO.println (toJson (rows.map ConstructorInput.check)).compress
