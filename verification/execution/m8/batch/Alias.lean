import Body
open Body
namespace Snapshot
-- All possible last definitions have to respect the proposed result.
def covers (P : V → Prop) (xs : List V) := ∀ v ∈ xs, P v

theorem merge (P : V → Prop) (xs ys : List V) :
    covers P (xs ++ ys) ↔ covers P xs ∧ covers P ys := by
  constructor
  · intro h
    exact ⟨fun v hv => h v (List.mem_append_left _ hv),
      fun v hv => h v (List.mem_append_right _ hv)⟩
  · rintro ⟨a,b⟩ v hv
    exact (List.mem_append.mp hv).elim (a v) (b v)

def stringValue : V → Prop | .str _ => True | _ => False

theorem conflict : ¬ covers stringValue [.str "s", .num 1] := by
  intro h
  exact h (.num 1) (by simp)

theorem recovered (prior : Body.Map) (k : String) :
    Body.read (Body.write prior k (.num 42)) k = .num 42 := by
  simp [Body.write,Body.read]
#print axioms merge
#print axioms conflict
#print axioms recovered
end Snapshot
