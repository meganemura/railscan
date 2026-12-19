import Lean.Data.Json
namespace PushExit
inductive Value where
| nilV | success | logged
open Value

-- Only normally completed branches. An exception can be recovered by logging.
inductive Finish where
| normal (v : Value)
| raised
open Finish

inductive Fetch : Finish → Prop
| response : Fetch (.normal success)
| absent : Fetch (.normal nilV)
| error : Fetch raised
| redirect {out} : Fetch out → Fetch out

inductive Capture : Value → Prop
| info : Capture logged
| fallback : Capture logged
| noLogger : Capture nilV

inductive Delivered : Value → Prop
| guard : Delivered nilV
| request {v} : Fetch (normal v) → Delivered v
| rescueLog {v} : Fetch raised → Capture v → Delivered v

def name : Value → String
| nilV => "nil"
| success => "::Net::HTTPSuccess"
| logged => "true"

def types := [name success,name nilV,name logged]
theorem fetched {o} (h : Fetch o) : o = normal success ∨ o = normal nilV ∨ o = raised := by
  induction h <;> simp_all

theorem sound {v} (h : Delivered v) : name v ∈ types := by
  cases h with
  | guard => simp [types]
  | request f =>
    have hh := fetched f
    simp at hh
    rcases hh with rfl | rfl <;> simp [types]
  | rescueLog _ c => cases c <;> simp [types]

example : Delivered logged ∧ name logged ∉ [name success,name nilV] :=
  ⟨.rescueLog .error .info,by decide⟩
end PushExit
#print axioms PushExit.sound
#eval IO.println (Lean.toJson PushExit.types).compress
