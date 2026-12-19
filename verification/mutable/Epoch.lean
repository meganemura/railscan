import Repeat

namespace Mutable.Delivery.Epoch
open Observer

-- A transient replacement may call the same supplied block, but
-- append via its binding after the block has returned. Snapshots
-- at both ends of the interval can still be identical.
inductive Mode where
  | ordinary | persistent | temporary | send
  deriving DecidableEq

def matchesReference (m : Mode) := decide (m ≠ .persistent)

def events (p : Plan) (m : Mode) :=
  [Op.copy true false] ++ producer p ++
  (if m = .ordinary then [] else [.edit false (.push .outside),.edit false (.push .outside)]) ++
  (if p.reset then [.alloc false [.fresh true]] else []) ++ fixup p.pop

def outcome (p : Plan) (m : Mode) := retain (events p m)

def witness : Plan := ⟨6,false,false,.immediate,0,false⟩

-- Even a predicate specialized to this caller cannot use identical
-- endpoint results alone to accept the clean call but reject its twin.
theorem indistinguishable (check : Plan → Bool → Bool)
    (sound : ∀ p m, check p (matchesReference m) = true → outcome p m = true) :
    check witness (matchesReference .ordinary) = false ∧ outcome witness .ordinary = true := by
  have no : outcome witness .temporary = false := by decide +kernel
  refine ⟨?_,by decide +kernel⟩
  cases e : check witness (matchesReference .ordinary) with
  | false => rfl
  | true =>
    have yes := sound witness .temporary e
    rw [no] at yes
    contradiction

-- A trusted inventory restricts the possible effects. If the only
-- changes allowed are these four, replay every one, not a sample.
def allowed (bounded : Bool) (p : Plan) :=
  bounded && [Mode.ordinary,.persistent,.temporary,.send].all (outcome p)

theorem robust {p bounded} (ok : allowed bounded p = true) (m : Mode) :
    bounded = true ∧ final (events p m) ≠ [] ∧ ∀ x ∈ final (events p m), x = Tag.token := by
  obtain ⟨b,all⟩ := Bool.and_eq_true_iff.mp ok
  have r : retain (events p m) = true := List.all_eq_true.mp all m (by cases m <;> simp)
  have yes : check [events p m] [events p m] true = true := by simp [check,r]
  exact ⟨b,(safe yes (List.mem_singleton.mpr rfl)).2⟩

#print axioms robust
#print axioms indistinguishable
end Mutable.Delivery.Epoch
