import Cleanup
open Body
namespace EachOrigin

abbrev Acc := Option V × List V

def step (go : Expr → M V) (name : String) (b : Expr) (v : V) (a : Acc) :
    M (ForInStep Acc) := do
  match ← yieldOne go name v b with
  | .error (.brk x) => return .done (some x,a.2)
  | .error e =>
    throw e
  | .ok _ => return .yield (none,a.2)

def loop (go : Expr → M V) (name : String) (b : Expr) (xs : List V) :=
  forIn xs (none,[]) (step go name b)

theorem unfoldEach {w : World} (h : w.permits key (.array xs) = true) :
    block go w "each" key (.array xs) name b =
    (do
      let a ← loop go name b xs
      match a.1 with | some r => pure r | none => pure (.array xs) : M V) := by
  simp [block,h,loop]
  congr 1
  funext a; cases a with | mk o _ => cases o <;> rfl

theorem cons :
    loop go name b (x::xs) =
    (do
      match ← yieldOne go name x b with
      | .error (.brk v) => pure (some v,[])
      | .error e => throw e
      | .ok _ => loop go name b xs : M Acc) := by
  simp [loop,List.forIn_cons,step,bind_assoc]
  congr 1
  funext o
  cases o with
  | ok => rfl
  | error e => cases e <;> rfl

inductive Walk (go : Expr → M V) (name : String) (b : Expr) :
    List V → State → Option V → State → Prop
  | empty : Walk go name b [] s none s
  | hit : (yieldOne go name x b).run s = (.ok (.error (.brk v)),t) →
      Walk go name b (x::xs) s (some v) t
  | more : (yieldOne go name x b).run s = (.ok (.ok a),u) →
      Walk go name b xs u result t → Walk go name b (x::xs) s result t

theorem bindRun {α β : Type} (m : M α) (k : α → M β) (t : State) :
    (m >>= k).run t = (ExceptT.bindCont k (m.run t).1).run (m.run t).2 := rfl

theorem trace (run : (loop go name b xs).run s = (.ok acc,t)) :
    Walk go name b xs s acc.1 t := by
  induction xs generalizing s with
  | nil =>
    change (Except.ok (ε := Exit) ((none,[]) : Acc),s) = _ at run
    cases run
    exact .empty
  | cons x xs ih =>
    rw [cons,bindRun] at run
    generalize h : (yieldOne go name x b).run s = y at run
    obtain ⟨r,u⟩ := y
    cases r with
    | error e => cases run
    | ok a =>
      cases a with
      | ok v => exact .more h (ih run)
      | error e =>
        cases e <;> cases run
        exact .hit h

theorem result {w : World} (h : w.permits key (.array xs) = true)
    (run : (block go w "each" key (.array xs) name b).run s = (.ok v,t)) :
    Walk go name b xs s none t ∧ v = .array xs ∨
    Walk go name b xs s (some v) t := by
  rw [unfoldEach h, bindRun] at run
  generalize f : (loop go name b xs).run s = y at run
  obtain ⟨r,u⟩ := y
  cases r with
  | error e => cases run
  | ok a =>
    obtain ⟨o,l⟩ := a
    cases o with
    | none => cases run; exact .inl ⟨trace f,rfl⟩
    | some x => cases run; exact .inr (trace f)

def post (inv : State → Prop) (jump : State → V → Prop) (t : State) : Option V → Prop
  | none => inv t
  | some v => jump t v

theorem invariant {inv : State → Prop} {jump : State → V → Prop}
    (advance : ∀ x s a u, inv s → (yieldOne go name x b).run s = (.ok (.ok a),u) → inv u)
    (stop : ∀ x s v t, inv s → (yieldOne go name x b).run s = (.ok (.error (.brk v)),t) → jump t v)
    (walk : Walk go name b xs s o t) (start : inv s) :
    post inv jump t o := by
  induction walk with
  | empty => exact start
  | hit h => exact stop _ _ _ _ start h
  | more h _ ih => exact ih (advance _ _ _ _ start h)

#print axioms result
#print axioms invariant
end EachOrigin
