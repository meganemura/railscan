import EachOrigin
import ExitStack
open Body EachOrigin ExitStack
namespace EachCleanup

def enter (s : State) (name : String) (x : V) :=
  if name.isEmpty then s else {s with locals := write s.locals name x}

def restore (s : State) (name : String) (t : State) :=
  if name.isEmpty then t else
    {t with locals := match s.locals.lookup name with
      | some old => write t.locals name old
      | none => t.locals.filter (·.1 != name)}

def expected (s : State) (name : String) (inv : State → Prop)
    (jump : State → V → Prop) : Claim :=
  fun o u => match o with
  | .ok _ | .error (.next _) => inv (restore s name u)
  | .error (.brk v) => jump (restore s name u) v
  | _ => True

def finish (inv : State → Prop) (jump : State → V → Prop) (t : State) : Result → Prop
  | .ok _ => inv t
  | .error (.brk v) => jump t v
  | _ => True

theorem callback (cert : Cert (expected s name inv jump) (go b) (enter s name x))
    (cb : (yieldOne go name x b).run s = (.ok r,t)) :
    finish inv jump t r := by
  unfold yieldOne at cb
  have pre (f : State → M (Except Exit V)) :
      (get >>= f).run s = (f s).run s := rfl
  have changeState (f : State → State) (g : Unit → M (Except Exit V)) :
      (modify f >>= g).run s = (g ()).run (f s) := rfl
  rw [pre] at cb
  unfold enter at cert
  cases hn : name.isEmpty <;> simp only [hn, Bool.false_eq_true, ite_false, ite_true, changeState] at cert cb
  all_goals
    rw [bindRun,Terminal.captureRun] at cb
    generalize h : (go b).run _ = p at cb
    obtain ⟨o,u⟩ := p
    have use := cert _ _ h
    cases hs : s.locals.lookup name <;>
    cases o with
    | ok => cases cb; simpa only [expected,restore,finish,hs,hn,Bool.false_eq_true,ite_false,ite_true] using use (by intro e; cases e)
    | error e =>
      cases e <;> cases cb <;> first | trivial | simpa only [expected,restore,finish,hs,hn,Bool.false_eq_true,ite_false,ite_true] using use (by intro e; cases e)

theorem sound {w : World} {go : Expr → M V}
    {inv : State → Prop} {jump : State → V → Prop}
    (permit : w.permits key (.array xs) = true)
    (cert : ∀ s x, inv s → Cert (expected s name inv jump) (go b) (enter s name x))
    (start : inv s)
    (run : (block go w "each" key (.array xs) name b).run s = (.ok v,t)) :
    (v = .array xs ∧ inv t) ∨ jump t v := by
  have keep : ∀ x s a u, inv s → (yieldOne go name x b).run s = (.ok (.ok a),u) → inv u :=
    fun x s _ _ h r => callback (cert s x h) r
  have leave : ∀ x s a u, inv s → (yieldOne go name x b).run s = (.ok (.error (.brk a)),u) → jump u a :=
    fun x s _ _ h r => callback (cert s x h) r
  rcases result permit run with ⟨walk,eq⟩|walk
  · exact .inl ⟨eq,invariant keep leave walk start⟩
  · exact .inr (invariant keep leave walk start)

#print axioms sound
end EachCleanup

namespace EachCleanup
-- Only positions reached after a successful prefix require callback evidence.
inductive Reach (go : Expr → M V) (name : String) (b : Expr) :
    List V → State → V → State → Prop
  | first : Reach go name b (x::xs) s x s
  | later : (yieldOne go name x b).run s = (.ok (.ok v),u) →
      Reach go name b xs u y t → Reach go name b (x::xs) s y t

theorem restricted {inv : State → Prop} {jump : State → V → Prop}
    (walk : Walk go name b xs s o t)
    (start : inv s)
    (cert : ∀ x u, Reach go name b xs s x u → inv u →
      Cert (expected u name inv jump) (go b) (enter u name x)) :
    post inv jump t o := by
  induction walk with
  | empty => exact start
  | hit h => exact callback (cert _ _ .first start) h
  | more h _ ih =>
    exact ih (callback (cert _ _ .first start) h)
      (fun x u r => cert x u (.later h r))

theorem origin {w : World} {go : Expr → M V}
    {inv : State → Prop} {jump : State → V → Prop}
    (permit : w.permits key (.array xs) = true)
    (cert : ∀ x u, Reach go name b xs s x u → inv u →
      Cert (expected u name inv jump) (go b) (enter u name x))
    (start : inv s)
    (run : (block go w "each" key (.array xs) name b).run s = (.ok v,t)) :
    (v = .array xs ∧ inv t) ∨ jump t v := by
  rcases result permit run with ⟨walk,eq⟩|walk
  · exact .inl ⟨eq,restricted walk start cert⟩
  · exact .inr (restricted walk start cert)

#print axioms origin
end EachCleanup
