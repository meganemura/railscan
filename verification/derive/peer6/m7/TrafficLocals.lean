import TrafficRange
open TrafficRange
namespace TrafficLocals

inductive Op where
  | destruct | left | right | unrelated

def transfer : Bool → Op → Bool
  | _, .destruct => true
  | _, .left | _, .right => false
  | known, .unrelated => known

abbrev Locals := Option Nat × Option Nat
inductive Step : Locals → Op → Locals → Prop where
  | load : Step old .destruct (endpoints xs)
  | left : Step old .left (x,old.2)
  | right : Step old .right (old.1,y)
  | other : Step old .unrelated old

inductive Run : Locals → List Op → Locals → Prop where
  | stop : Run s [] s
  | more : Step s op next → Run next ops final → Run s (op::ops) final

theorem linked (run : Run s ops final) (known : flag = true → Contains rbs s)
    (ok : ops.foldl transfer flag = true) : Contains rbs final := by
  induction run generalizing flag with
  | stop => exact known ok
  | @more s op next ops final step _ ih =>
    apply ih (flag := transfer flag op) _ ok
    cases step with
    | load => exact fun _ => rangeResult _
    | left | right => intro h; contradiction
    | other => exact known

theorem sibling (run : Run s ops (lo,hi)) (ok : ops.foldl transfer false = true)
    (guard : lo ≠ none) : ∃ n, hi = some n :=
  highPresent (linked run (by simp) ok) guard
#print axioms sibling
end TrafficLocals
