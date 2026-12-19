import Factory
import JsonFrame
namespace JsonLife
open Body Terminal Correlated JsonFrame

structure Keys where
  code : String
  desc : String
  separate : code ≠ desc

def init (k : Keys) (h : Body.Map) (c d : String) :=
  write (write h k.code (.sym c)) k.desc (.str d)

inductive Later (k : Keys) : Body.Map → Body.Map → Prop where
  | stop : Later k h h
  | put : Later k h u → key ≠ k.code → key ≠ k.desc →
      Later k h (write u key value)

theorem other {h key name v} (ne : key ≠ name) :
    Body.read (write h key v) name = Body.read h name := by
  unfold Body.read write
  have nk : (name == key) = false := beq_eq_false_iff_ne.mpr (Ne.symm ne)
  induction h with
  | nil => simp [List.lookup,nk]
  | cons x xs ih =>
    obtain ⟨a,b⟩ := x
    by_cases same : a = key
    · subst a; simpa [List.lookup,nk] using ih
    · by_cases hit : a = name
      · subst a; simp [List.lookup,nk,same]
      · have na : (name == a) = false := beq_eq_false_iff_ne.mpr (Ne.symm hit)
        simpa [List.lookup,nk,same,na] using ih

theorem stable {k h c d u} (tr : Later k (init k h c d) u) :
    Body.read u k.code = .sym c ∧ Body.read u k.desc = .str d := by
  induction tr with
  | stop =>
    unfold init
    rw [other (Ne.symm k.separate)]
    simp [Body.read, write]
  | put _ hc hd ih => rwa [other hc, other hd]

def liftVal : V → Val
  | .sym x => .sym x
  | .str x => .str x
  | .null => .nil
  | .bool b => .flag b
  | _ => .other

def start (k : Keys) (u : Body.Map) : Phase :=
  .read (liftVal (Body.read u k.code)) (liftVal (Body.read u k.desc))

theorem fromFactory {w fuel site code arg msg s v t k u}
    (input : IsText (Body.read s.locals arg) ∨ Body.read s.locals arg = .null)
    (ok : Allows w fuel (Factory.make site code arg msg) s (.normal v) t)
    (ctor : ∀ text, (invoke w site w.self [.sym code,.str text]).run s = (.ok v,t) →
      ∃ h, Later k (init k h code text) t.heap)
    (after : Later k t.heap u)
    (args : List Val) (r : Val)
    (normal : RestFrame.Run JsonFrame.Step Done args (start k u) r) :
    ∃ d, r = .record (.str code) (some (.str d)) ∧ Bound r := by
  obtain ⟨d,call⟩ := Factory.sent input ok
  obtain ⟨h,tr⟩ := ctor d call
  have both : Later k (init k h code d) u := by
    clear normal
    induction after with
    | stop => exact tr
    | put _ hc hd ih => exact .put ih hc hd
  obtain ⟨hc,hd⟩ := stable both
  unfold start at normal
  rw [hc,hd] at normal
  cases normal with
  | finish h => cases h
  | more h run =>
    cases h
    cases run with
    | more h => cases h
    | finish h => cases h; exact ⟨d,rfl,.present⟩
#print axioms fromFactory
end JsonLife

namespace JsonLife
open Body JsonFrame
-- Direct construction omits the optional description. The code key
-- remains required, but a required description would be unsound.
example : ∃ r, RestFrame.Run Step Done [] (.read (.sym "x") .nil) r ∧
    Bound r ∧ ¬ ∃ d, r = .record (.str "x") (some (.str d)) := by
  refine ⟨_,.more .convert (.finish .pack),.missing,?_⟩
  simp [compact]

-- A write through an alias does not qualify as an unrelated update.
theorem lost (k : Keys) (h : Body.Map) (c d : String) :
    ¬ Later k (init k h c d) (write (init k h c d) k.desc .null) := by
  intro tr
  have bad := (stable tr).2
  simp [Body.read,write] at bad
#print axioms lost
end JsonLife
