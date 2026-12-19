import Body
open Body
namespace LastEach
variable (go : Expr → M V) (key name : String) (b : Expr)
def walk (w : World) (xs : List V) := block go w "each" key (.array xs) name b

def loop (xs : List V) : M (Option V × List V) :=
  forIn xs (none,[]) fun v acc => do
    match ← yieldOne go name v b with
    | .error (.brk x) => return .done (some x,acc.2)
    | .error e => throw e
    | .ok _ => return .yield (none,acc.2)

theorem expose (w : World) (xs : List V) (allowed : w.permits key (.array xs) = true) :
    walk go key name b w xs = (loop go name b xs >>= fun r => match r.1 with | some v => pure v | none => pure (.array xs)) := by
  simp [walk,block,allowed,loop]
  congr 1 <;> funext z <;> cases z.1 <;> simp_all

theorem step {α β : Type} (m : M α) (k : α → M β) (s : State) :
    (m >>= k).run s =
      match m.run s with
      | (.ok x,t) => (k x).run t
      | (.error e,t) => (.error e,t) := by
  change (ExceptT.bindCont k (m.run s).1).run (m.run s).2 = _
  cases (m.run s) with
  | mk a t => cases a <;> rfl

def Safe (x : V) (s : State) : Prop :=
  ∀ v t, (yieldOne go name x b).run s ≠ (.ok (.error (.brk v)),t)

def Stops (x : V) (s : State) : Prop :=
  ∀ v t, (yieldOne go name x b).run s ≠ (.ok (.ok v),t)

theorem forced (xs : List V) (last : V)
    (safe : ∀ x ∈ xs ++ [last], ∀ s, Safe go name b x s)
    (stop : ∀ s, Stops go name b last s) (s : State) :
    ∃ e t, (loop go name b (xs ++ [last])).run s = (.error e,t) := by
  induction xs generalizing s with
  | nil =>
    simp [loop]
    cases h : (yieldOne go name last b).run s with
    | mk o u =>
      cases o with
      | error e => exact ⟨e,u,by rw [step,h]⟩
      | ok z =>
        cases z with
        | ok v => exact False.elim (stop s v u h)
        | error e =>
          cases e with
          | brk v => exact False.elim (safe last (by simp) s v u h)
          | _ => exact ⟨_,u,by rw [step,h]; rfl⟩
  | cons x xs ih =>
    simp [loop]
    cases h : (yieldOne go name x b).run s with
    | mk o u =>
      cases o with
      | error e => exact ⟨e,u,by rw [step,h]⟩
      | ok z =>
        cases z with
        | ok v =>
          rw [step,h]
          exact ih (fun y hy => safe y (List.mem_cons_of_mem _ hy)) u
        | error e =>
          cases e with
          | brk v => exact False.elim (safe x (by simp) s v u h)
          | _ => exact ⟨_,u,by rw [step,h]; rfl⟩

theorem noFallthrough (w : World) (xs : List V) (last : V)
    (allowed : w.permits key (.array (xs ++ [last])) = true)
    (safe : ∀ x ∈ xs ++ [last], ∀ s, Safe go name b x s)
    (stop : ∀ s, Stops go name b last s) (s : State) :
    ∃ e t, (block go w "each" key (.array (xs ++ [last])) name b).run s = (.error e,t) := by
  obtain ⟨e,t,h⟩ := forced go name b xs last safe stop s
  refine ⟨e,t,?_⟩
  rw [← walk,expose go key name b w _ allowed,step,h]

#print axioms noFallthrough
end LastEach
