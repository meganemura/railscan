import Bridge
open ReaderBridge RubyEval Sigfactory.SourceExits
namespace Lift

def rename (f : Nat → Nat) : Value → Value
| .object n => .object (f n)
| v => v

def out (f : Nat → Nat) : Outcome → Outcome
| .normal v => .normal (rename f v)
| o => o

theorem decompose (p : Outcome × Heap) : ∃ o h, p = (o,h) := ⟨p.1,p.2,rfl⟩
def field (e : Env) (h : Heap) := (h e.self key).getD Value.nilValue

@[simp] theorem live (f v) : truth (rename f v) = truth v := by cases v <;> rfl

-- Equality of the single observable field is sufficient. No injectivity:
-- the input and old field may alias. Exceptional heaps are related too.
theorem simulation (f : Nat → Nat) (a b : Env) (arg : b.argument = rename f a.argument)
    (c : Code) (h k : Heap) (rel : field b k = rename f (field a h)) :
    (run b k (lower c)).1 = out f (run a h (lower c)).1 ∧
    field b (run b k (lower c)).2 = rename f (field a (run a h (lower c)).2) := by
  induction c generalizing h k with
  | read =>
    unfold field at *
    simp [lower,run,Sigfactory.SourceExits.get,frame,rel,out]
  | arg | yes | no | null | fail =>
    simp [lower,run,Sigfactory.SourceExits.get,frame,rel,out,arg,rename]
  | put x ih =>
    have pair := ih h k rel
    obtain ⟨o,u,r⟩ := decompose (run a h (lower x))
    obtain ⟨p,v,s⟩ := decompose (run b k (lower x))
    simp [r,s] at pair
    rw [pair.1] at s
    cases o <;> simp [lower,run,r,s,out,field] <;> exact pair.2
  | safe x ih =>
    have pair := ih h k rel
    obtain ⟨o,u,r⟩ := decompose (run a h (lower x))
    obtain ⟨p,v,s⟩ := decompose (run b k (lower x))
    simp [r,s] at pair
    rw [pair.1] at s
    cases o with
    | normal z => cases z <;> simp [lower,run,r,s,out,rename,pair.2]
    | _ => simp [lower,run,r,s,out,pair.2]
  | both x y ih iy | either x y ih iy =>
    have pair := ih h k rel
    obtain ⟨o,u,r⟩ := decompose (run a h (lower x))
    obtain ⟨p,v,s⟩ := decompose (run b k (lower x))
    simp [r,s] at pair
    rw [pair.1] at s
    cases o <;> simp [lower,run,r,s,out,pair.2]
    split <;> first | exact iy u v pair.2 | simp [pair.2]
  | choose x y z ih iy iz =>
    have pair := ih h k rel
    obtain ⟨o,u,r⟩ := decompose (run a h (lower x))
    obtain ⟨p,v,s⟩ := decompose (run b k (lower x))
    simp [r,s] at pair
    rw [pair.1] at s
    cases o <;> simp [lower,run,r,s,out,pair.2]
    split <;> first | exact iy u v pair.2 | exact iz u v pair.2

def canon : Env := ⟨2,.object 0⟩
def initial (cached : Bool) : Heap := fun _ _ => if cached then some (.object 1) else none

def tag : Value → String
| .object _ => "::Coupon"
| .boolean true => "true"
| .boolean false => "false"
| .nilValue => "nil"

def emit : Outcome → List String
| .normal (.object n) => if n ≤ 1 then ["::Coupon"] else []
| .normal v => [tag v]
| _ => []

def outcomes (c : Code) (cached : Bool) := (run canon (initial cached) (lower c)).1
def bounds (c : Code) := emit (outcomes c false) ++ emit (outcomes c true)
def valid (c : Code) := [false,true].all fun cached =>
  match outcomes c cached with
  | .normal (.object n) => decide (n ≤ 1)
  | .unknown => false
  | _ => true

def signature (c : Code) := bytes ("class Box\n  def run: (::Coupon) -> (" ++
  String.intercalate " | " (bounds c).eraseDups ++ ")\nend\n")

def accepts (c : Code) (sig : Bytes) : Bool :=
  valid c && !(bounds c).isEmpty && sig == signature c

def HasType (C : Nat → Prop) (v : Value) (ts : List String) : Prop :=
  tag v ∈ ts ∧ match v with | .object n => C n | _ => True

theorem typed {C : Nat → Prop} {f : Nat → Nat} {v : Value} {c : Code} (b : Bool)
    (ok : valid c = true) (inputs : ∀ i, i ≤ 1 → C (f i))
    (result : Outcome.normal v = out f (outcomes c b)) : HasType C v (bounds c) := by
  have sub : ∀ t ∈ emit (outcomes c b), t ∈ bounds c := by
    cases b <;> simp [bounds] <;> grind
  have h := List.all_eq_true.mp ok b (by cases b <;> simp)
  cases eq : outcomes c b with
  | normal w =>
    rw [eq] at result sub
    simp [out] at result
    subst v
    cases w with
    | object n =>
      simp [eq] at h
      exact ⟨sub _ (by simp [emit,h,tag,rename]),inputs n h⟩
    | boolean z => cases z <;> exact ⟨sub _ (by simp [emit,tag,rename]), trivial⟩
    | nilValue => exact ⟨sub _ (by simp [emit,tag,rename]), trivial⟩
  | _ => simp [eq,out] at result

theorem sound {C : Nat → Prop} {src sig t c e h v post}
    (source : checked src c = some t) (ok : accepts c sig = true)
    (arg : ∃ i, e.argument = .object i ∧ C i)
    (old : nullable C (field e h))
    (normal : Allows e h t (.normal v) post) :
    src = program c ∧ sig = signature c ∧ HasType C v (bounds c) := by
  obtain ⟨hs,ht⟩ := correspondence source
  subst t
  simp [accepts] at ok
  refine ⟨hs,ok.2,?_⟩
  obtain ⟨i,hi,ci⟩ := arg
  have general : ∀ (b : Bool) (f : Nat → Nat), f 0 = i →
      (∀ n, n ≤ 1 → C (f n)) →
      field e h = rename f (field canon (initial b)) → HasType C v (bounds c) := by
    intro b f hf hc he
    have sim := (simulation f canon e (by simp [canon,rename,hf,hi]) c _ h he).1
    rw [normal.1] at sim
    exact typed b ok.1.1 hc sim
  cases hx : field e h with
  | nilValue => exact general false (fun _ => i) rfl (fun _ _ => ci) hx
  | boolean b => simp [hx,nullable] at old
  | object j =>
    simp [hx,nullable] at old
    apply general true (fun n => if n = 0 then i else j) rfl _ hx
    intro n _
    split <;> assumption

end Lift
#print axioms Lift.simulation
#print axioms Lift.sound

namespace Lift
def samples : List Code :=
  [.read,.arg,.yes,.no,.null,.fail,.put .arg,.both .read .arg,.either .read (.put .arg),
   .safe .read,.choose .read .arg .no,.both (.put .arg) .fail,
   .either (.put .null) .read,.choose (.put .arg) .read .fail,
   .both (.either .read .arg) (.safe .arg)]
def report (c : Code) :=
  let sig := signature c
  (program c, bounds c, if accepts c sig then some sig else none,
    accepts c (sig ++ [32]), (checked (program c ++ [32]) c).isSome)
#eval IO.println (Lean.toJson (samples.map report)).compress
end Lift
