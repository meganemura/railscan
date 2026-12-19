import Lift
open ReaderBridge RubyEval Sigfactory.SourceExits
namespace Mixed

-- Argument object 0 is typed. An object in the old field must be a Voucher.
def states : List Value := [.nilValue,.boolean false,.boolean true,.object 1]
def start (w : Value) : Heap := fun _ _ => some w
def result (c : Code) (w : Value) := (run Lift.canon (start w) (lower c)).1
def usable : Outcome → Bool
| .normal (.object n) => n ≤ 1
| .unknown => false
| _ => true
def emit : Outcome → List String
| .normal (.object 1) => ["::Voucher"]
| o => Lift.emit o

def has (C D : Nat → Prop) (v : Value) (ts : List String) : Prop :=
  match v with
  | .object n => ("::Coupon" ∈ ts ∧ C n) ∨ ("::Voucher" ∈ ts ∧ D n)
  | z => Lift.tag z ∈ ts

def types (c : Code) := states.flatMap fun w => emit (result c w)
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

theorem sound {C D : Nat → Prop} {src sig t c e h v post}
    (source : checked src c = some t) (ok : check c sig = true)
    (arg : ∃ i, e.argument = .object i ∧ C i)
    (old : ∀ j, Lift.field e h = .object j → D j)
    (normal : Allows e h t (.normal v) post) :
    src = program c ∧ sig = signature c ∧ has C D v (types c) := by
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
  have sub : ∀ u ∈ emit (result c w), u ∈ types c :=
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
      have hn : n = 0 ∨ n = 1 := by omega
      rcases hn with rfl | rfl
      · exact Or.inl ⟨sub _ (by simp [emit,Lift.emit]),by rw [hf]; exact ci⟩
      · have hw1 : w = .object 1 := by
          have absent : w ≠ .object 1 → False := by
            intro hne
            have fixed : Lift.field Lift.canon (start w) =
                Lift.rename (fun _ => 0) (Lift.field Lift.canon (start w)) := by
              cases w with
              | object j => simp [states] at hw; subst j; exact False.elim (hne rfl)
              | nilValue | boolean => rfl
            have p := (Lift.simulation (fun _ => 0) Lift.canon Lift.canon rfl c _ _ fixed).1
            unfold result at eq
            rw [eq] at p
            simp [Lift.out,Lift.rename] at p
          exact Classical.byContradiction absent
        subst w
        exact Or.inr ⟨sub _ (by simp [emit]),old _ he⟩
    | boolean b => cases b <;> exact sub _ (by simp [emit,Lift.emit,Lift.tag,Lift.rename])
    | nilValue => exact sub _ (by simp [emit,Lift.emit,Lift.tag,Lift.rename])
  | _ => simp [eq,Lift.out] at sim

end Mixed
#print axioms Mixed.sound
namespace Mixed
def report (c : Code) :=
  let sig := signature c
  (program c, types c, if check c sig then some sig else none,
   check c (sig ++ [32]), (checked (program c ++ [32]) c).isSome)
end Mixed

#eval IO.println (Lean.toJson (Lift.samples.map Mixed.report)).compress
