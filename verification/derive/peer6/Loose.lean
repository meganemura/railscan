import Lift
open ReaderBridge RubyEval Sigfactory.SourceExits
namespace Loose

-- Argument object 0 is typed. No assumptions at all on the old field.
def states : List Value := [.nilValue,.boolean false,.boolean true,.object 1]
def start (w : Value) : Heap := fun _ _ => some w
def result (c : Code) (w : Value) := (run Lift.canon (start w) (lower c)).1
def usable : Outcome → Bool
| .normal (.object n) => n == 0
| .unknown => false
| _ => true
def types (c : Code) := states.flatMap fun w => Lift.emit (result c w)
def signature (c : Code) := bytes ("class Box\n  def run: (::Coupon) -> (" ++
  String.intercalate " | " (types c).eraseDups ++ ")\nend\n")
def check (c : Code) (sig : Bytes) : Bool :=
  states.all (fun w => usable (result c w)) && !(types c).isEmpty && sig == signature c

theorem covers (w : Value) (i : Nat) :
    ∃ a ∈ states, ∃ f : Nat → Nat, f 0 = i ∧ w = Lift.rename f a := by
  cases w with
  | nilValue => exact ⟨.nilValue,by simp [states],fun _ => i,rfl,rfl⟩
  | boolean b =>
    exact ⟨.boolean b,by cases b <;> simp [states],fun _ => i,rfl,rfl⟩
  | object j => exact ⟨.object 1,by simp [states],fun n => if n = 0 then i else j,rfl,rfl⟩

theorem sound {C : Nat → Prop} {src sig t c e h v post}
    (source : checked src c = some t) (ok : check c sig = true)
    (arg : ∃ i, e.argument = .object i ∧ C i)
    (normal : Allows e h t (.normal v) post) :
    src = program c ∧ sig = signature c ∧ Lift.HasType C v (types c) := by
  obtain ⟨hs,ht⟩ := correspondence source
  subst t
  simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
  refine ⟨hs,ok.2,?_⟩
  obtain ⟨i,hi,ci⟩ := arg
  obtain ⟨w,hw,f,hf,he⟩ := covers (Lift.field e h) i
  have sim : Outcome.normal v = Lift.out f (result c w) := by
    have p := (Lift.simulation f Lift.canon e (by simp [Lift.canon,hi,Lift.rename,hf])
      c (start w) h he).1
    rw [normal.1] at p
    exact p
  have sub : ∀ u ∈ Lift.emit (result c w), u ∈ types c :=
    fun _ hu => List.mem_flatMap.mpr ⟨w,hw,hu⟩
  have safe := List.all_eq_true.mp ok.1.1 w hw
  cases eq : result c w with
  | normal z =>
    rw [eq] at sim sub safe
    simp [Lift.out] at sim
    subst v
    cases z with
    | object n =>
      simp [usable] at safe
      subst n
      exact ⟨sub _ (by simp [Lift.emit,Lift.tag,Lift.rename]),by simp [Lift.rename,hf,ci]⟩
    | boolean b => cases b <;> exact ⟨sub _ (by simp [Lift.emit,Lift.tag,Lift.rename]),trivial⟩
    | nilValue => exact ⟨sub _ (by simp [Lift.emit,Lift.tag,Lift.rename]),trivial⟩
  | _ => simp [eq,Lift.out] at sim

example : types (.both .read .arg) = ["nil","false","::Coupon","::Coupon"] := by rfl
example : check (.either .read .arg) (signature (.either .read .arg)) = false := by rfl
end Loose
#print axioms Loose.sound
namespace Loose
def report (c : Code) :=
  let sig := signature c
  (program c, types c, if check c sig then some sig else none,
   check c (sig ++ [32]), (checked (program c ++ [32]) c).isSome)
end Loose

namespace Loose
-- Any escape of a nonargument ID defeats *every* union in Lift's vocabulary.
-- The countermodel gives only the argument Coupon membership.
theorem escape {c w n} (bad : result c w = .normal (.object n)) (different : n ≠ 0)
    (ts : List String) :
    ∃ (C : Nat → Prop) (post : Heap), (∃ i, Lift.canon.argument = .object i ∧ C i) ∧
      Allows Lift.canon (start w) (lower c) (.normal (.object n)) post ∧
      ¬ Lift.HasType C (.object n) ts := by
  refine ⟨fun i => i = 0,(run Lift.canon (start w) (lower c)).2,⟨0,rfl,rfl⟩,
    ⟨?_,by simp⟩,fun h => different h.2⟩
  change (run Lift.canon (start w) (lower c)).1 = _ at bad
  rw [← bad]

example (ts : List String) :
    ∃ (C : Nat → Prop) (post : Heap), (∃ i, Lift.canon.argument = .object i ∧ C i) ∧
      Allows Lift.canon (start (.object 1)) (lower (.either .read .arg))
        (.normal (.object 1)) post ∧ ¬ Lift.HasType C (.object 1) ts :=
  escape rfl (by decide) ts
end Loose
#print axioms Loose.escape
#eval IO.println (Lean.toJson (Lift.samples.map Loose.report)).compress
