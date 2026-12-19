import Lean.Data.Json
namespace RescueFlow
structure Rule where
  normal : List String
  guards : List String
  handlers : List (List String)
deriving Lean.FromJson

inductive Exit where
  | result (t : String)
  | returned (t : String)
  | raised (e : String)

inductive Execute (r : Rule) : Exit → Prop where
  | done : t ∈ r.normal → Execute r (.result t)
  | early : t ∈ r.guards → Execute r (.returned t)
  | exception : Execute r (.raised e)

-- Match can be nondeterministic. A nonmatching exception escapes.
inductive Resolve (r : Rule) : Exit → Exit → Prop where
  | pass : Resolve r e e
  | caught : ts ∈ r.handlers → t ∈ ts → Resolve r (.raised e) (.result t)
  | rethrow : Resolve r (.raised e) (.raised e')

def infer (r : Rule) := (r.normal ++ r.guards ++ r.handlers.flatten).eraseDups

def value : Exit → Option String
  | .result t | .returned t => some t
  | .raised _ => none

theorem sound (exec : Execute r e) (resolved : Resolve r e out)
    (normal : value out = some t) : t ∈ infer r := by
  simp only [infer,List.mem_eraseDups,List.mem_append]
  cases resolved with
  | pass =>
    cases exec with
    | done h => cases normal; exact .inl (.inl h)
    | early h => cases normal; exact .inl (.inr h)
    | exception => cases normal
  | caught h m => cases normal; exact .inr (List.mem_flatten.mpr ⟨_,h,m⟩)
  | rethrow => cases normal

theorem handler_necessary (h : ts ∈ r.handlers) (m : t ∈ ts)
    (claim : ∀ e out v, Execute r e → Resolve r e out →
      value out = some v → v ∈ (proposed : List String)) : t ∈ proposed :=
  claim (.raised "error") (.result t) t .exception (.caught h m) rfl
end RescueFlow
#print axioms RescueFlow.sound
#print axioms RescueFlow.handler_necessary
open Lean RescueFlow
def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let .ok rs := Json.parse data >>= fromJson? (α := List Rule)
    | throw (IO.userError "bad IR")
  unless rs.all (fun r => !r.normal.isEmpty && r.handlers.all (fun ts => !ts.isEmpty)) do
    throw (IO.userError "missing outcome")
  IO.println (toJson (rs.map infer)).compress
