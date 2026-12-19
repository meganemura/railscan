import SitePartitionCore
import WholeCore
import StructFrameCore
open Lean
namespace JointReplay

structure Binding where
  site : String
  expected : List Whole.Entry
  finalEntries : List Whole.Entry
  anonymous : Option StructFrame.Row
  deriving FromJson

def valid (b : Binding) :=
  Whole.check b.expected b.finalEntries &&
  match b.anonymous with
  | some row => b.expected.isEmpty && StructFrame.check row
  | none => !b.expected.isEmpty

structure Bundle where
  audit : SitePartition.Audit
  bindings : List Binding
  deriving FromJson

def check (r : Bundle) :=
  SitePartition.check r.audit && r.audit.missing.isEmpty &&
  r.bindings.map Binding.site == r.audit.entries.map SitePartition.Entry.site &&
  r.bindings.all valid

theorem locate (ok : check r = true) (h : site ∈ r.audit.inventory) :
    ∃ b ∈ r.bindings, b.site = site ∧ valid b = true := by
  simp only [check,Bool.and_eq_true,beq_iff_eq,List.all_eq_true] at ok
  have hs := (SitePartition.exactCover ok.1.1.1 site).mpr h
  have empty : r.audit.missing = [] := by simpa using ok.1.1.2
  simp only [SitePartition.slots,empty,List.append_nil,← ok.1.2] at hs
  obtain ⟨b,m,eq⟩ := List.mem_map.mp hs
  exact ⟨b,m,eq,ok.2 b m⟩

def Supported (P : Whole.Entry → Prop) (b : Binding) :=
  match b.anonymous with
  | some row => StructFrame.check row = true ∧ b.finalEntries = []
  | none => b.finalEntries ≠ [] ∧ ∀ e ∈ b.finalEntries, P e

theorem transport {P : Whole.Entry → Prop} (ok : check r = true)
    (mem : e ∈ SitePartition.kept r.audit cut)
    (premise : ∀ b ∈ r.bindings, b.site = e.site →
      (∀ d ∈ e.deps, d ∉ cut) → ∀ t ∈ b.expected, P t) :
    ∃ b ∈ r.bindings, b.site = e.site ∧ Supported P b := by
  have audit : SitePartition.check r.audit = true := by
    simp only [check,Bool.and_eq_true] at ok
    exact ok.1.1.1
  obtain ⟨b,h,eq,v⟩ := locate ok (SitePartition.unique audit mem).1
  refine ⟨b,h,eq,?_⟩
  have before := premise b h eq (SitePartition.survives.mp mem).2
  simp only [valid,Bool.and_eq_true] at v
  have same : b.expected = b.finalEntries := by
    have hh := v.1
    simp only [Whole.check,Bool.and_eq_true,decide_eq_true_eq] at hh
    exact hh.1
  unfold Supported
  cases ha : b.anonymous with
  | none =>
    refine ⟨?_,Whole.transport v.1 before⟩
    rw [← same]
    simpa [ha] using v.2
  | some frame =>
    have hh : b.expected = [] ∧ StructFrame.check frame = true := by simpa [ha] using v.2
    exact ⟨hh.2,same.symm.trans hh.1⟩
#print axioms locate
#print axioms transport
end JointReplay

def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List JointReplay.Bundle)
    | throw (IO.userError "bad bundles")
  IO.println (toJson (rows.map JointReplay.check)).compress
