namespace UntilId
variable {S C V : Type}

-- Normal traces only. Failure to allocate, raises and divergence need
-- no normal postcondition. The counter transition may stop at any point.
structure Ops (S C V : Type) where
  fresh : S → C → S → Prop
  valid : S → C → Bool → S → Prop
  retry : S → S → Prop
  read : S → C → V → S → Prop

inductive Run (w : Ops S C V) : S → V → S → Prop
  | accept : w.fresh s c u → w.valid u c true z → w.read z c v t → Run w s v t
  | again : w.fresh s c u → w.valid u c false z → w.retry z b → Run w b v t → Run w s v t

theorem localBound {w : Ops S C V} {ok : S → V → Prop} :
    (∀ s v t, Run w s v t → ok t v) ↔
    (∀ s c u z v t, w.fresh s c u → w.valid u c true z → w.read z c v t → ok t v) := by
  constructor
  · exact fun h _ _ _ _ _ _ f g r => h _ _ _ (.accept f g r)
  · intro h s v t path
    induction path with
    | accept f g r => exact h _ _ _ _ _ _ f g r
    | again _ _ _ _ ih => exact ih

theorem generate {w : Ops S C V} (field : S → C → V) (string : V → Prop)
    (init : ∀ s c u, w.fresh s c u → string (field u c))
    (frame : ∀ u c z, w.valid u c true z → string (field u c) → string (field z c))
    (getter : ∀ z c v t, w.read z c v t → v = field z c)
    (path : Run w s v t) : string v := by
  apply (localBound (w := w) (ok := fun _ x => string x)).mpr _ s v t path
  intro a c u z x b f g r
  rw [getter _ _ _ _ r]
  exact frame _ _ _ g (init _ _ _ f)

#print axioms localBound
#print axioms generate
end UntilId
