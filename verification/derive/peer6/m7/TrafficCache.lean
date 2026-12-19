import TrafficFlow
open TrafficFlow
namespace TrafficCache
inductive Op where
  | store | clear | other | interfere
  deriving Lean.FromJson

inductive Write : Option Int → Op → Option Int → Prop where
  | store : Write old .store (some (encode score))
  | clear : Write old .clear none
  | other : Write old .other old
  | interfere : Write old .interfere new

inductive Reach : Option Int → List Op → Option Int → Prop where
  | stop : Reach v [] v
  | more : Write v op w → Reach w rest out → Reach v (op::rest) out

inductive State where
  | integer | fallback | either
def update : State → Op → State
  | _, .store => .integer
  | _, .clear => .fallback
  | s, .other => s
  | _, .interfere => .either

def represents : State → Option Int → Prop
  | .integer, v => ∃ n, v = some n
  | .fallback, v => v = none
  | .either, _ => True

theorem stable (r : Reach v ops w) (p : represents s v) :
    represents (ops.foldl update s) w := by
  induction r generalizing s with
  | stop => exact p
  | more step _ ih =>
    apply ih
    cases step with
    | store => exact ⟨_,rfl⟩
    | clear => rfl
    | other => exact p
    | interfere => trivial

def ty : State → String
  | .integer => "::Integer"
  | .fallback => "::Float"
  | .either => "(::Integer | ::Float)"

def accepts : String → Score → Prop
  | t,.half => t = "::Float" ∨ t = "(::Integer | ::Float)"
  | t,.rounded _ => t = "::Integer" ∨ t = "(::Integer | ::Float)"

theorem readBack (r : Reach v ops w) :
    accepts (ty (ops.foldl update .either)) (cached w) := by
  have h := stable (s:=.either) r trivial
  cases eq : ops.foldl update State.either with
  | integer =>
    rw [eq] at h
    obtain ⟨n,rfl⟩ := h
    exact Or.inl rfl
  | fallback =>
    rw [eq] at h
    have nil : w = none := h
    rw [nil]
    exact Or.inl rfl
  | either => cases w <;> exact Or.inr rfl

#print axioms readBack
end TrafficCache

namespace TrafficCache
theorem existsState (s : State) : ∃ v, represents s v := by
  cases s with
  | integer => exact ⟨some 0,0,rfl⟩
  | fallback => exact ⟨none,rfl⟩
  | either => exact ⟨none,trivial⟩

theorem previous (ok : represents (update s op) w) :
    ∃ v, represents s v ∧ Write v op w := by
  obtain ⟨v,p⟩ := existsState s
  cases op with
  | store =>
    obtain ⟨n,rfl⟩ := ok
    exact ⟨v,p,.store (score:=.rounded n)⟩
  | clear =>
    have eq : w = none := ok
    exact ⟨v,p,eq.symm ▸ Write.clear⟩
  | other => exact ⟨w,ok,.other⟩
  | interfere => exact ⟨v,p,.interfere⟩

theorem realize (ok : represents (ops.foldl update s) w) :
    ∃ v, represents s v ∧ Reach v ops w := by
  induction ops generalizing s with
  | nil => exact ⟨w,ok,.stop⟩
  | cons op rest ih =>
    obtain ⟨u,p,run⟩ := ih (s:=update s op) ok
    obtain ⟨v,r,step⟩ := previous p
    exact ⟨v,r,.more step run⟩
#print axioms realize
end TrafficCache

open TrafficCache
def main (args : List String) : IO Unit := do
  let traces ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List (List Op)))
  IO.println (Lean.toJson (traces.map fun ops => ty (ops.foldl update .either))).compress
