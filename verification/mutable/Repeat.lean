import DeliveryInventory
namespace Mutable.Delivery
open Observer Yield.Setup

def immune (p : Plan) := copy p || absent p || (p.reset && !live p)

-- Only edits are allowed here. No allocation, copy or rebinding.
def writesB (es : List Op) := ∀ x ∈ es, ∃ e, x = Op.edit true e

theorem appendB {l r} (a : writesB l) (b : writesB r) : writesB (l++r) := by
  intro x h
  rcases List.mem_append.mp h with e|e
  · exact a x e
  · exact b x e

theorem bundle {es} (h : writesB es) (s : Store) :
    (es.foldl step s).env = s.env ∧ (es.foldl step s).fresh = s.fresh ∧
      (∀ i, i ≠ s.env true → (es.foldl step s).heap i = s.heap i) ∧ Op.barrier ∉ es := by
  induction es generalizing s with
  | nil => simp
  | cons x xs ih =>
    obtain ⟨e,rfl⟩ := h x (by simp)
    obtain ⟨env,fresh,cell,no⟩ := ih (fun y mem => h y (by simp [mem])) (change s true e)
    refine ⟨env,fresh,?_,by simp [no]⟩
    intro i ne
    exact (cell i ne).trans (by simp [change,ne])

def fixup (pop : Bool) : List Op :=
  if pop then [.edit false (.pop 1),.edit false (.push (.fresh true))] else []

theorem isolation {l r} (hl : writesB l) (hr : writesB r) (pop : Bool) :
    retain ([.copy true false] ++ l ++ [.alloc false [.fresh true]] ++ fixup pop ++ r) = true := by
  let s := l.foldl step (step start (.copy true false))
  have left := bundle hl (step start (.copy true false))
  have disjoint : s.fresh ≠ s.env true := by
    unfold s
    rw [left.1,left.2.1]
    decide +kernel
  let t := (fixup pop).foldl step (step s (.alloc false [.fresh true]))
  have ne : t.env false ≠ t.env true := by cases pop <;> exact disjoint
  have value : t.heap (t.env false) = [.token] := by
    cases pop <;> simp [t,fixup,step,applyCmd,Yield.Setup.bind,change,applyEdit,span,
      Sigfactory.ArrayGap.splice,tag]
  have right := bundle hr t
  have no : Op.barrier ∉ fixup pop := by cases pop <;> simp [fixup]
  have eq : final ([.copy true false] ++ l ++ [.alloc false [.fresh true]] ++ fixup pop ++ r) = [.token] := by
    simp only [final,List.foldl_append,List.foldl_cons,List.foldl_nil]
    change (r.foldl step t).heap ((r.foldl step t).env false) = _
    rw [right.1,right.2.2.1 _ ne,value]
  rw [retain,eq]
  simp [left.2.2.2,right.2.2.2,no]

end Mutable.Delivery

namespace Mutable.Delivery

theorem noUse {p : Plan} (m : mutation p = []) : retain (ops p) = true := by
  have target : producer p = [] ∨ producer p = [.edit true (.push (.fresh true))] ∨
      producer p = [.edit false (.push (.fresh true))] := by
    unfold producer
    split
    · cases decide (p.expr = 3) <;> simp
    · simp
  unfold ops
  rw [m]
  rcases target with h|h|h <;> rw [h] <;> cases p.whenRun <;> cases p.reset <;>
    cases p.pop <;> decide +kernel

theorem stays {p : Plan} (yes : immune p = true) : retain (ops p) = true := by
  by_cases no : mutation p = []
  · exact noUse no
  have a : absent p = false := by
    cases e : absent p
    · rfl
    · simp [mutation,e] at no
  have c : copy p = false := by
    cases e : copy p
    · rfl
    · simp [mutation,e] at no
  simp [immune,c,a] at yes
  have prodB : writesB (producer p) := by
    have outside := yes.2
    simp [live] at outside
    simp [absent] at a
    unfold producer
    split
    next mem =>
      have eq : p.expr = 3 := by simp at mem; grind
      simp [writesB,eq]
    · simp [writesB]
  have mutB : writesB (mutation p) := by
    unfold mutation
    split
    · simp [writesB]
    · intro x hx
      obtain ⟨_,eq⟩ := List.mem_replicate.mp hx
      simp [eq,yes.2]
  have nil : writesB [] := by simp [writesB]
  unfold ops
  rw [yes.1]
  change retain ([.copy true false] ++ _ ++ _ ++ [.alloc false [.fresh true]] ++ fixup p.pop ++ _ ++ _) = true
  cases h : p.whenRun <;> simp only [↓reduceIte,reduceCtorEq,List.append_nil]
  · rw [List.append_assoc [_] (producer p)]
    simpa only [List.append_nil] using isolation (appendB prodB mutB) nil p.pop
  · exact isolation prodB mutB _
  · rw [List.append_assoc _ (producer p)]
    exact isolation nil (appendB prodB mutB) _

#print axioms stays
end Mutable.Delivery

namespace Mutable.Delivery

def probe (p : Plan) := { p with whenRun := .replay, count := 1, unwrap := true }

-- A single replay into the current cell witnesses the converse.
theorem necessity {p : Plan} (hit : retain (ops (probe p)) = true) : immune p = true := by
  by_cases good : immune p = true
  · exact good
  simp [immune] at good
  have inject : mutation (probe p) =
      [.edit (!(live p)) (.push .outside)] := by
    simp [mutation,probe,absent,copy,nested,live]
    simp [copy] at good
    simp [absent] at good
    grind
  have prod : producer (probe p) = [] ∨
      producer (probe p) = [.edit true (.push (.fresh true))] ∨
      producer (probe p) = [.edit false (.push (.fresh true))] := by
    unfold producer
    split
    · cases decide ((probe p).expr = 3) <;> simp
    · simp
  unfold ops at hit
  rw [inject] at hit
  simp only [show (probe p).whenRun = .replay from rfl,
    show (probe p).reset = p.reset from rfl, show (probe p).pop = p.pop from rfl,
    ↓reduceIte,reduceCtorEq] at hit
  have forced : (p.reset = false ∧ live p = false) ∨ live p = true := by
    cases e : live p <;> simp_all only [Bool.false_eq_true, or_true, or_false, and_true] <;> grind
  rcases prod with h|h|h <;> rw [h] at hit <;>
    rcases forced with ⟨r,l⟩|l <;> rw [l] at hit
  all_goals
    try rw [r] at hit
  all_goals
    cases e : p.reset <;> cases f : p.pop <;> simp only [e,f] at * <;> contradiction

end Mutable.Delivery

namespace Mutable.Delivery

-- No bound on the multiplicity of appends is needed. This does not
-- quantify over arbitrary block bodies, only over the timing grammar.
theorem allCounts (p : Plan) :
    immune p = true ↔
      ∀ t n d, retain (ops {p with whenRun := t, count := n, unwrap := d}) = true := by
  constructor
  · intro h t n d
    exact stays (p := {p with whenRun := t, count := n, unwrap := d}) h
  · intro h
    exact necessity (h .replay 1 true)

#print axioms allCounts
end Mutable.Delivery
