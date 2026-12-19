import Setup

namespace EffectPath
open Yield Yield.Setup Observer

-- A whole pass must be inert. A disabled individual write might become
-- enabled later in this pass or in the next one.
def idle (h : Heap) (body : List Push) :=
  body.all fun a => !enabled h a

theorem unchanged {h body} (ok : idle h body = true) : run body h = h := by
  induction body with
  | nil => rfl
  | cons a as ih =>
    simp [idle] at ok
    have eq : step h a = h := by funext i; simp [step, ok.1]
    rw [run, eq]
    exact ih (by simpa [idle] using ok.2)

theorem fixed {t body h i v} (seen : Seen t body h i v)
    (ok : idle h body = true) (hc : clean t h) : v = .token := by
  induction seen with
  | here found => exact hc _ (List.mem_of_getElem? found)
  | later _ _ ih => exact ih (by rwa [unchanged ok]) (by rwa [unchanged ok])

def accepts (s : Store) (x : Bool) (ops : List Action) :=
  approve s x ops || ((s.heap (s.env x)).all (fun v => decide (v = Tag.token)) &&
    idle s.heap (ops.map (resolve s)))

theorem sound {s x ops v} (ok : accepts s x ops = true)
    (seen : Seen (s.env x) (ops.map (resolve s)) s.heap 0 v) : v = .token := by
  rcases Bool.or_eq_true_iff.mp ok with old | extra
  · exact allIterations old seen
  obtain ⟨c,d⟩ := Bool.and_eq_true_iff.mp extra
  exact fixed seen d (fun _ h => of_decide_eq_true (List.all_eq_true.mp c _ h))

#print axioms sound
end EffectPath
