import JobState
open JobState JobExit
namespace RecurringFrame

variable {S V : Type}
abbrev Frame (V : Type) := String × List V

inductive Transit (hop : Frame V → Frame V → Prop) : Frame V → Frame V → Prop
  | start : Transit hop f f
  | step : Transit hop f g → hop g h → Transit hop f h

theorem preserved {hop : Frame V → Frame V → Prop}
    (stable : ∀ c g, hop (c,[]) g → g = (c,[]))
    (path : Transit hop (name,[]) delivered) : delivered = (name,[]) := by
  induction path with
  | start => rfl
  | step _ edge ih => rw [ih] at edge; exact stable _ _ edge

theorem result {hop : Frame V → Frame V → Prop} {m : Sem S V}
    {dispatch : Frame V → Plan} {body : Plan}
    (stable : ∀ c g, hop (c,[]) g → g = (c,[]))
    (path : Transit hop (name,[]) delivered)
    (resolve : dispatch (name,[]) = body)
    (rules : Rules m) (e : Exit m (dispatch delivered) s v t)
    (live : ∀ k ∈ required body, Stable m k) :
    ∃ k ∈ infer body, allow m t v k := by
  rw [preserved stable path, resolve] at e
  exact selective rules e live

#print axioms result
end RecurringFrame

structure TaskPlan where
  owner : String
  plan : Plan
  deriving Lean.FromJson

def main (args : List String) : IO Unit := do
  let rows ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List TaskPlan))
  IO.println (Lean.toJson (rows.map fun r => (r.owner, infer r.plan))).compress

namespace RecurringFrame
variable {S V : Type}

-- Standard loop, no escaping StopIteration, the only break has no argument.
inductive Clear (step : S → Nat → S → Prop) (nilValue : V) : S → V → S → Prop
  | stop : step s 0 t → Clear step nilValue s nilValue t
  | more : step s (n+1) u → Clear step nilValue u v t → Clear step nilValue s v t

theorem clearResult {step : S → Nat → S → Prop} {z : V}
    (run : Clear step z s v t) : v = z := by
  induction run with
  | stop => rfl
  | more _ _ ih => exact ih

inductive Interpret (new : S → V → S → Prop) (run : S → V → V → S → Prop) :
    S → V → S → Prop
  | normal : new s v m → run m v ignored t → Interpret new run s v t

theorem interpreterResult {new : S → V → S → Prop} {run : S → V → V → S → Prop}
    {member : S → V → Prop}
    (alloc : ∀ s v m, new s v m → member m v)
    (preserve : ∀ m v r t, run m v r t → member m v → member t v)
    (e : Interpret new run s v t) : member t v := by
  cases e with
  | normal h r => exact preserve _ _ _ _ r (alloc _ _ _ h)

#print axioms clearResult
#print axioms interpreterResult
end RecurringFrame
