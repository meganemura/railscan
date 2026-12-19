import Lean.Data.Json
namespace EntryJoin
structure Cert where
  supplied : List String
  fallback : List String
  entry : List String
  requires : List String
  deriving Lean.FromJson

def check (live : List String) (c : Cert) :=
  !c.requires.isEmpty && c.requires.all (fun k => decide (k ∈ live)) &&
  !c.supplied.isEmpty && !c.fallback.isEmpty &&
  (c.supplied ++ c.fallback).all (fun k => decide (k ∈ c.entry)) &&
  c.entry.all (fun k => decide (k ∈ c.supplied ++ c.fallback))

def has (sem : String → V → Prop) (ts : List String) (v : V) :=
  ∃ t ∈ ts, sem t v

inductive Bind (evalDefault : S → V → S → Prop) : Option V → S → V → S → Prop
  | supplied : Bind evalDefault (some v) s v s
  | omitted : evalDefault s v t → Bind evalDefault none s v t

theorem sound {c : Cert} {sem : String → V → Prop} {ev : S → V → S → Prop}
    (ok : check live c = true)
    (given : ∀ x, input = some x → has sem c.supplied x)
    (contract : ∀ x u, ev s x u → has sem c.fallback x)
    (bound : Bind ev input s v t) : has sem c.entry v := by
  have incl := (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp ok).1).2
  have both : has sem (c.supplied ++ c.fallback) v := by
    cases bound with
    | supplied =>
      obtain ⟨k,h,a⟩ := given _ rfl
      exact ⟨k,List.mem_append.mpr (.inl h),a⟩
    | omitted h =>
      obtain ⟨k,hk,a⟩ := contract _ _ h
      exact ⟨k,List.mem_append.mpr (.inr hk),a⟩
  obtain ⟨k,h,a⟩ := both
  exact ⟨k,of_decide_eq_true (List.all_eq_true.mp incl k h),a⟩

theorem revoke {c : Cert} {live : List String} (missing : k ∈ c.requires) (gone : k ∉ live) :
    check live c = false := by
  have bad : c.requires.all (fun j => decide (j ∈ live)) = false := by
    cases h : c.requires.all (fun j => decide (j ∈ live)) with
    | false => rfl
    | true => exact False.elim (gone (of_decide_eq_true (List.all_eq_true.mp h k missing)))
  simp [check,bad]
#print axioms sound
#print axioms revoke
end EntryJoin

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List (List String × EntryJoin.Cert)))
  IO.println (Lean.toJson (cases.map fun (live,c) => EntryJoin.check live c)).compress
