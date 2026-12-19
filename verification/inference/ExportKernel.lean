/-
Fix one complete dependency relation and one set of local exclusions.
The greatest admissible domain is the complement of the least set of
exclusions reachable against the direction of supply. A change to the
program or the exclusions requires a fresh certificate.
-/
namespace ExportKernel

variable {Slot : Type} (needs : Slot → Slot → Prop) (bad : Slot → Prop)

inductive Rejected : Slot → Prop where
  | direct {s} : bad s → Rejected s
  | consumer {s t} : needs s t → Rejected t → Rejected s

structure Safe (kept : Slot → Prop) : Prop where
  clean : ∀ s, kept s → ¬bad s
  closed : ∀ s t, kept s → needs s t → kept t

theorem safe : Safe needs bad (fun s => ¬Rejected needs bad s) := by
  constructor
  · exact fun _ h b => h (.direct b)
  · exact fun _ _ h e r => h (.consumer e r)

theorem greatest {kept : Slot → Prop} (h : Safe needs bad kept) :
    ∀ s, kept s → ¬Rejected needs bad s := by
  intro s k r
  induction r with
  | direct b => exact h.clean _ k b
  | consumer edge _ ih => exact ih (h.closed _ _ k edge)

#print axioms safe
#print axioms greatest
end ExportKernel
