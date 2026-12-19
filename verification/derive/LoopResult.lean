import Lean.Data.Json
namespace LoopResult
inductive Event where
  | yielded (value : String)
  | next (value : String)
  | stop (value : String)
  | escape (value : String)
  | raised

def finish (done : String) : List Event → Option String
  | [] => some done
  | .yielded _ :: xs | .next _ :: xs => finish done xs
  | .stop t :: _ | .escape t :: _ => some t
  | .raised :: _ => none

def permitted (ts : List String) : Event → Prop
  | .stop t | .escape t => t ∈ ts
  | _ => True

theorem bound (events : List Event) (ok : ∀ e ∈ events, permitted ts e)
    (ret : finish done events = some v) : v ∈ done :: ts := by
  induction events with
  | nil => simp [finish] at ret; simp [ret]
  | cons e xs ih =>
    have head := ok e (by simp)
    have tail := fun y (hy : y ∈ xs) => ok y (by simp [hy])
    cases e with
    | next | yielded => exact ih tail ret
    | stop | escape =>
      simp [finish] at ret
      subst v
      exact List.mem_cons_of_mem _ head
    | raised => cases ret

-- Finite normal paths through recursive forwarding, e.g. headline updates.
inductive Forward (base : List String) : String → Prop where
  | leaf : v ∈ base → Forward base v
  | sibling : Forward base v → Forward base v
  | missing : Forward base "nil"
theorem recursion (h : Forward ts v) : v ∈ "nil" :: ts := by
  induction h with
  | leaf m => exact List.mem_cons_of_mem _ m
  | sibling _ ih => exact ih
  | missing => simp

example : finish "nil" [.yielded "::Integer",.next "true"] = some "nil" := rfl
example : finish "::Array" [.stop "nil"] = some "nil" := rfl
end LoopResult
#print axioms LoopResult.bound
#print axioms LoopResult.recursion
namespace LoopResult
structure Summary where
  done : String
  exits : List String
deriving Lean.FromJson

def types (s : Summary) := (s.done :: s.exits).eraseDups

theorem included {s : Summary} (events : List Event)
    (ok : ∀ e ∈ events, permitted s.exits e)
    (ret : finish s.done events = some v) : v ∈ types s := by
  simpa [types] using bound events ok ret
end LoopResult
#print axioms LoopResult.included
open Lean LoopResult
def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let .ok rows := Json.parse raw >>= fromJson? (α := List Summary)
    | throw (IO.userError "bad loop summaries")
  IO.println (toJson (rows.map types)).compress
