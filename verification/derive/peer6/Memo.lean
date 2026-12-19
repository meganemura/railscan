import Bridge
open RubyEval ReaderBridge Sigfactory.SourceExits
namespace Memo
def code : Code := .either .read (.put .arg)
def rbs := bytes "class Box\n  def run: (::Coupon) -> ::Coupon\nend\n"
def isCoupon (C : Nat → Prop) (v : Value) := ∃ n, v = .object n ∧ C n

-- The original program can return a truthy non-Coupon on a cache hit.
-- Without the field invariant the argument contract alone cannot suffice.
theorem hit (e : Env) (h : Heap) (n : Nat) (old : h e.self key = some (.object n)) :
    run e h (lower code) = (.normal (.object n),h) := by
  simp [code,lower,run,Sigfactory.SourceExits.get,frame,old,truth]

theorem sound {src sig t e h v post} {C : Nat → Prop}
    (source : checked src code = some t) (signature : sig = rbs)
    (arg : isCoupon C e.argument)
    (field : ∀ w, h e.self key = some w → truth w = true → isCoupon C w)
    (normal : Allows e h t (.normal v) post) :
    src = program code ∧ sig = rbs ∧ isCoupon C v ∧ post e.self key = some v := by
  obtain ⟨hs,ht⟩ := correspondence source
  refine ⟨hs,signature,?_⟩
  subst t
  have hr := normal.1
  simp only [code, lower, run, Sigfactory.SourceExits.get, frame] at hr
  split at hr
  · rename_i live
    cases hr
    cases old : h e.self key with
    | none => simp [old,truth] at live
    | some w =>
      simp [old] at live
      exact ⟨field w old live, rfl⟩
  · cases hr
    exact ⟨arg, by simp⟩
theorem counterexample (e : Env) (h : Heap) (C : Nat → Prop)
    (old : h e.self key = some (.boolean true)) :
    run e h (lower code) = (.normal (.boolean true), h) ∧ ¬ isCoupon C (.boolean true) := by
  simp [code,lower,run,Sigfactory.SourceExits.get,frame,old,truth,isCoupon]

example : checked (bytes "class Box\n  attr_reader :record\n  def run(x) = (record || (@record = x))\nend\n") code = some (lower code) := by
  unfold checked
  rw [ite_eq_left (by rfl)]
end Memo
#print axioms Memo.sound
